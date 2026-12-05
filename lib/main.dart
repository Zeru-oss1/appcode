import 'dart:async';
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'firebase_options.dart';
import 'services/app_session.dart';
import 'services/app_update_service.dart';
import 'services/firebase_service.dart' as fb; // Prefix to avoid conflict
import 'services/maintenance_service.dart';
import 'services/notification_listener_service.dart';
import 'services/owner_device_session_service.dart';
import 'services/pin_service.dart';
import 'services/sim_lock_service.dart';
import 'services/background_notification_handler.dart';
import 'services/orphan_event_checker.dart'; // Phase 2: Retry Window
import 'screens/recovery_wrapper.dart'; // Phase 3: Recovery wrapper
import 'screens/offline_gate_screen.dart'; // Offline gate
import 'shared_widgets/app_update_gate.dart';
import 'shared_widgets/maintenance_gate.dart';
import 'auth_screens/login/login_page.dart';
import 'auth_screens/pin_login_screen.dart';

// Global recovery state (Phase 3)
RecoveryState? _recoveryState;
List<Map<String, dynamic>>? _pendingEvents;
String? _startupDisplacedByDeviceLabel;
bool _startupSimChanged = false;
bool _startupTooManyPins = false;
// PR 2 review A3: a forced exit (new SIM / 5th wrong PIN) is pending at start-up.
// Nothing that serves the old session may start then (recovery, listener, watcher).
bool _startupForcedExit = false;

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Firebase initialize with proper configuration
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  // HEADLESS ISOLATE REGISTRATION
  await BackgroundNotificationHandler.registerCallback();
  debugPrint('✅ Background callback registered for headless isolate');

  // Load AppSession
  await AppSession.load();

  // PR 1: if background OfferPublisher stopped capture because another owner
  // phone activated while Flutter was closed, finish local sign-out + phone
  // cleanup now and show emergency guidance on LoginPage.
  _startupDisplacedByDeviceLabel = await OwnerDeviceSessionService.instance
      .consumeNativeDisplacementNotice();
  if (_startupDisplacedByDeviceLabel != null) {
    await AppSession.signOutFully(clearRememberedPhone: true);
  }

  // PR 2 SIM lock: a new, unregistered SIM signed the owner out natively
  // (offline) while Flutter was closed → finish the same clean sign-out and
  // open a blank LoginPage with guidance. Native → Dart handler for the
  // on-screen case is attached here too. The notice is cleared only after a
  // successful sign-out (otherwise retried on resume/next start, and the
  // same-account PIN shortcut stays blocked meanwhile).
  SimLockService.instance.attachNativeHandler();
  if (await SimLockService.instance.finishPendingSignOutAtStartup()) {
    _startupSimChanged = true;
  }

  // PR 2 review: recover the 5th-wrong-PIN exit by its persisted UID.
  // A1: a marker that a newer OTP + PIN session replaced never signs that
  // session out (no login loop; decided offline from local values).
  // A2: an unreadable marker signs nobody out; PIN-only stays refused later
  // (LoginPage / PinLoginScreen ask again) and OTP + PIN still works.
  final pinRecoveryAuthUid = FirebaseAuth.instance.currentUser?.uid ?? '';
  String? forcedPinUid;
  if (pinRecoveryAuthUid.isEmpty) {
    forcedPinUid = (await PinService.readForcedExitMarker()).marker?.uid;
  } else if (await PinService.forcedExitFor(
        pinRecoveryAuthUid,
        otpProof: false,
      ) ==
      ForcedExit.applies) {
    forcedPinUid = pinRecoveryAuthUid;
  }
  if (forcedPinUid != null) {
    _startupTooManyPins = true;
    final res = await AppSession.signOutFully(clearRememberedPhone: true);
    if (res.firebaseSignedOut && res.localCleanupComplete) {
      await PinService.completeForcedSignOut(forcedPinUid);
    }
  }
  _startupForcedExit =
      _startupSimChanged ||
      _startupTooManyPins ||
      SimLockService.instance.forcedSignOutPending;

  final startupUid = FirebaseAuth.instance.currentUser?.uid ?? '';
  final pendingOtpActivation =
      startupUid.isNotEmpty &&
      await OwnerDeviceSessionService.instance.hasPendingOtpActivation(
        startupUid,
      );
  final hasSaved = await AppSession.hasSavedUser;

  // DIRECTIVE 3: CRASH RECOVERY (MANDATORY)
  // Scenario: App crashed after Firestore write but before MethodChannel save
  // Result: businessId exists in Firestore but NOT in EncryptedSharedPreferences
  // Solution: Recover businessId from Firestore on startup
  // PR 1: never recover or arm capture while OTP takeover confirmation or local
  // PIN setup is still incomplete (`pendingOtpActivation` or `!hasSaved`).
  if (AppSession.signedOutOnDevice ||
      pendingOtpActivation ||
      !hasSaved ||
      _startupForcedExit) {
    _recoveryState = RecoveryState.success;
  } else {
    await _recoverBusinessIdIfNeeded();
  }

  // Debug: session state
  debugPrint('─── AppSession.load() complete ───');
  debugPrint('  hasSavedUser : $hasSaved');
  debugPrint('  phoneNumber  : "${AppSession.phoneNumber}"');
  debugPrint('  role         : "${AppSession.role}"');
  debugPrint('  businessId   : "${AppSession.businessId}"');
  debugPrint('  signedOut    : ${AppSession.signedOutOnDevice}');
  debugPrint('  pendingOtp   : $pendingOtpActivation');
  debugPrint('──────────────────────────────────');

  // Only the business owner's phone reads SMS/bank notifications
  if (!AppSession.signedOutOnDevice &&
      !pendingOtpActivation &&
      hasSaved &&
      !_startupForcedExit &&
      AppSession.role == 'owner') {
    await NotificationListenerService.instance.initialize();
    debugPrint('✅ NotificationListenerService initialized (owner)');

    // Background sync handled entirely by Native Kotlin WorkManager
    // NO Dart polling - Flutter engine dies when app is backgrounded
  }

  // Task 9: non-blocking Maintenance Mode bridge (covers both Owner & Employee).
  unawaited(MaintenanceService.instance.initialize());
  // O97: non-blocking Force/Soft update bridge (same Remote Config owner).
  unawaited(AppUpdateService.instance.initialize());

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

class PayBirrApp extends StatefulWidget {
  const PayBirrApp({super.key});

  @override
  State<PayBirrApp> createState() => _PayBirrAppState();
}

class _PayBirrAppState extends State<PayBirrApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Start active-device watcher AFTER MaterialApp mounts `appNavigatorKey`
    // so an immediate displacement snapshot always navigates with the warning.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!AppSession.signedOutOnDevice &&
          !_startupForcedExit &&
          !SimLockService.instance.forcedSignOutPending &&
          AppSession.role == 'owner') {
        final uid = FirebaseAuth.instance.currentUser?.uid ?? '';
        unawaited(
          OwnerDeviceSessionService.instance.hasPendingOtpActivation(uid).then((
            pending,
          ) {
            if (!pending && AppSession.role == 'owner') {
              OwnerDeviceSessionService.instance.startWatchingActiveDevice();
            }
          }),
        );
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(
        OwnerDeviceSessionService.instance
            .checkPendingNativeDisplacementOnResume(),
      );
      unawaited(SimLockService.instance.checkOnResume());
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaintenanceBackGuard(
      child: MaterialApp(
        navigatorKey: appNavigatorKey,
        debugShowCheckedModeBanner: false,
        title: 'PayBirr',
        theme: ThemeData(
          primaryColor: const Color(0xFF0052CC),
          fontFamily: 'Roboto',
          snackBarTheme: SnackBarThemeData(
            backgroundColor: const Color(0xFF111827),
            contentTextStyle: const TextStyle(
              color: Color(0xFFFFFFFF),
              fontSize: 13.5,
              fontWeight: FontWeight.w500,
            ),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ),
        navigatorObservers: [AppUpdateService.instance.navigatorObserver],
        builder: (context, child) {
          // O97: Force update sits above Maintenance — updating is the only
          // thing the user can fix themselves.
          return AppUpdateGate(
            child: MaintenanceGate(
              child: child ?? const SizedBox.shrink(),
            ),
          );
        },
        home: RecoveryWrapper(
          recoveryState: _recoveryState ?? RecoveryState.success,
          pendingEvents: _pendingEvents,
          child: _resolveHome(),
        ),
      ),
    );
  }

  /// LOCAL-FIRST STARTUP ROUTING (CRITICAL: 0 Firestore Reads)
  ///
  /// Architecture:
  /// 1. Firebase Auth check
  /// 2. Local cache complete? → PinLoginScreen (0 Firestore reads!)
  /// 3. Local cache incomplete? → Firestore sync ONCE
  /// 4. Route to appropriate screen
  ///
  /// Security: Lazy validation via Firestore Rules + Global 403 Handler
  Widget _resolveHome() {
    return FutureBuilder<Widget>(
      future: _determineStartupRoute(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        return snapshot.data!;
      },
    );
  }

  /// CRITICAL: Local-First Startup Logic (Rule 24: Minimize Firestore Reads)
  Future<Widget> _determineStartupRoute() async {
    final displacedLabel =
        _startupDisplacedByDeviceLabel ??
        OwnerDeviceSessionService.instance
            .consumePendingStartupDisplacedLabel();
    if (displacedLabel != null) {
      _startupDisplacedByDeviceLabel = null;
      return LoginPage(displacedByDeviceLabel: displacedLabel);
    }
    if (_startupSimChanged || SimLockService.instance.forcedSignOutPending) {
      _startupSimChanged = false;
      return const LoginPage(notice: LoginNotice.simChanged);
    }
    if (_startupTooManyPins) {
      _startupTooManyPins = false;
      return const LoginPage(notice: LoginNotice.tooManyPinAttempts);
    }

    // ═══════════════════════════════════════════════════════════════
    // STEP 1: Firebase Auth Check
    // ═══════════════════════════════════════════════════════════════
    final currentUser = FirebaseAuth.instance.currentUser;

    if (currentUser == null) {
      // G1: signed out → make sure no capture scope survived an earlier failed
      // cleanup (retry is safe and idempotent). Capture stays blocked either way.
      await AppSession.clearSignedOutOnDevice();
      await AppSession.retryNativeScopeCleanup();
      debugPrint('[STARTUP] No Firebase Auth → LoginPage (OTP)');
      return const LoginPage();
    }

    if (AppSession.signedOutOnDevice) {
      debugPrint('[STARTUP] Signed out on device → LoginPage');
      return const LoginPage();
    }

    // PR 1: if the app was closed after OTP before PIN + takeover confirmation
    // completed, never sync businessId or arm native capture on cold start.
    if (await OwnerDeviceSessionService.instance.hasPendingOtpActivation(
      currentUser.uid,
    )) {
      if (await AppSession.hasSavedUser &&
          AppSession.authUid == currentUser.uid) {
        debugPrint(
          '[STARTUP] Pending OTP activation with local PIN → PinLoginScreen(fromOtp: true)',
        );
        return PinLoginScreen(
          language: AppSession.language.isEmpty
              ? 'English'
              : AppSession.language,
          fullName: AppSession.fullName.isEmpty ? 'Owner' : AppSession.fullName,
          phoneNumber: AppSession.phoneNumber.isEmpty
              ? (currentUser.phoneNumber ?? '')
              : AppSession.phoneNumber,
          fromOtp: true,
          onSuccess: () {},
        );
      }
      debugPrint(
        '[STARTUP] Incomplete OTP activation without local PIN → signOutFully → LoginPage',
      );
      await AppSession.signOutFully(clearRememberedPhone: true);
      return const LoginPage();
    }

    debugPrint('[STARTUP] Firebase Auth exists: ${currentUser.uid}');

    // ═══════════════════════════════════════════════════════════════
    // STEP 2: Local Cache Completeness Check (NO FIRESTORE YET!)
    // ═══════════════════════════════════════════════════════════════
    final hasCompleteLocalCache =
        currentUser != null &&
        AppSession.authUid == currentUser.uid &&
        AppSession.fullName.isNotEmpty &&
        AppSession.role.isNotEmpty;

    if (hasCompleteLocalCache) {
      debugPrint('[STARTUP] ✅ Local cache complete - 0 Firestore reads');
      // Skip to Step 4 (onboarding check) - NO FIRESTORE!
    } else {
      // ═══════════════════════════════════════════════════════════════
      // STEP 3: Firestore Sync (ONLY if Local Incomplete)
      // ═══════════════════════════════════════════════════════════════
      debugPrint('[STARTUP] ⚠️ Local incomplete - fetching from Firestore...');

      if (currentUser == null) {
        debugPrint('[STARTUP] ❌ No currentUser - routing to LoginPage');
        return const LoginPage();
      }

      try {
        final userProfile = await fb.FirebaseService.getUserProfile(
          currentUser.uid,
        );

        if (userProfile != null) {
          // Sync server → local
          AppSession.authUid = currentUser.uid;
          AppSession.fullName = userProfile['fullName'] ?? AppSession.fullName;
          AppSession.role = userProfile['role'] ?? AppSession.role;
          // An employee's shop comes from the accepted invitation, never
          // from the profile (it can hold an old owner shop name).
          if (AppSession.role == 'owner') {
            AppSession.businessName =
                userProfile['businessName'] ?? AppSession.businessName;
            AppSession.businessId =
                userProfile['businessId'] ?? AppSession.businessId;
          }
          AppSession.phoneNumber =
              userProfile['phoneNumber'] ??
              AppSession.phoneNumber ??
              currentUser.phoneNumber ??
              '';

          await AppSession.save();

          debugPrint('[STARTUP] ✅ Synced from Firestore');
          debugPrint('   fullName: ${AppSession.fullName}');
          debugPrint('   role: ${AppSession.role}');
        } else {
          debugPrint('[STARTUP] ⚠️ No Firestore profile - new user');
        }
      } catch (e) {
        debugPrint('[STARTUP] ❌ Firestore sync failed: $e');

        // Critical error if cache is empty
        final isCritical =
            AppSession.fullName.isEmpty && AppSession.role.isEmpty;

        if (isCritical) {
          // 🚫 OFFLINE GATE - Block with retry screen
          return OfflineGateScreen(
            language: AppSession.language.isNotEmpty
                ? AppSession.language
                : 'English',
            onRetry: () {},
          );
        }

        // Has partial cache - proceed with warning
        debugPrint('[STARTUP] ⚠️ Offline but has partial cache');
      }
    }

    // ═══════════════════════════════════════════════════════════════
    // STEP 4: Onboarding Completeness Check (LOCAL ONLY)
    // ═══════════════════════════════════════════════════════════════

    // Sync authUid if needed
    if (currentUser != null && AppSession.authUid != currentUser.uid) {
      AppSession.authUid = currentUser.uid;
      await AppSession.save();
    }

    // Profile incomplete → re-verify with a real OTP.
    //
    // The user left before Profile Setup stored their name, so no local
    // PIN and no Firestore PIN verifier exist yet — there is nothing to
    // unlock with, and an unfinished account must not be treated as an
    // established one. Sending them to LoginPage means a fresh real OTP
    // (LoginPage only short-circuits OTP for accounts whose profile IS
    // complete), after which OTPVerificationScreen resumes registration at
    // Profile Setup. The existing users/{uid} document is updated there,
    // never duplicated.
    if (AppSession.fullName.isEmpty) {
      debugPrint('[STARTUP] Profile incomplete → LoginPage (fresh OTP)');
      return const LoginPage();
    }

    // Role not selected — profile IS complete (name + PIN exist), so this
    // is a trusted resume: PinLoginScreen unlocks locally and its
    // role-empty safety net lands the user back on RoleSelectionPage.
    if (AppSession.role.isEmpty) {
      debugPrint('[STARTUP] Role not selected → PinLoginScreen → role select');
      return PinLoginScreen(
        language: AppSession.language.isEmpty ? 'English' : AppSession.language,
        fullName: AppSession.fullName,
        phoneNumber: AppSession.phoneNumber.isEmpty
            ? (currentUser?.phoneNumber ?? '')
            : AppSession.phoneNumber,
        onSuccess: () {},
      );
    }

    // ═══════════════════════════════════════════════════════════════
    // STEP 5: Role-Specific Onboarding Check
    // ═══════════════════════════════════════════════════════════════

    if (AppSession.role == 'owner') {
      // §19: an unfinished shop setup reopens the setup page (after the PIN).
      if (AppSession.businessId.isEmpty || AppSession.shopSetupOpen) {
        // Review 2026-11-07: this page opened without the PIN, like the
        // employee page did. PIN first; then shop setup.
        debugPrint('[STARTUP] Owner without businessId → PIN → OwnerDashboardPage');
        if (!await AppSession.hasSavedUser) return const LoginPage();
        return PinLoginScreen(
          language: AppSession.language.isEmpty
              ? 'English'
              : AppSession.language,
          fullName: AppSession.fullName.isEmpty
              ? 'Owner'
              : AppSession.fullName,
          phoneNumber: AppSession.phoneNumber.isEmpty
              ? (currentUser.phoneNumber ?? '')
              : AppSession.phoneNumber,
          openOwnerSetup: true,
          onSuccess: () {},
        );
      }

      // G1: bind the native capture scope to THIS uid + business (fail closed).
      if (await AppSession.hasSavedUser) {
        await AppSession.ensureOwnerCaptureScope();
      } else {
        return const LoginPage();
      }
    } else if (AppSession.role == 'employee') {
      // The local shop name can be missing although the employee is still
      // connected (older builds wiped it). Ask the server before routing.
      var employeeCheckOffline = false;
      // Removed by the owner (e.g. app reinstalled before the notice was
      // confirmed): go on to EmployeeMainScreen, which shows the notice and
      // clears the stale shop pointer on [እሺ]. The invitation page would
      // skip both.
      var employeeRemoved = false;
      // authUid was synced to the signed-in user above.
      if (AppSession.businessName.isEmpty && AppSession.authUid.isNotEmpty) {
        fb.EmployeeConnectionCheck? check;
        try {
          check = await fb.FirebaseService.checkEmployeeConnection(
            AppSession.authUid,
          ).timeout(const Duration(seconds: 6));
        } catch (e) {
          debugPrint('[STARTUP] employee check failed: ${e.runtimeType}');
        }
        if (check == null) {
          // No proof either way: continue; EmployeeMainScreen checks again
          // online and the rules deny any request without access.
          employeeCheckOffline = true;
          debugPrint('[STARTUP] Employee check unavailable → continue');
        } else if (check.state == fb.EmployeeConnectionState.connected) {
          AppSession.businessName = check.shopLabel;
          try {
            await AppSession.save();
          } catch (e) {
            debugPrint('[STARTUP] shop name save failed: ${e.runtimeType}');
          }
          debugPrint('[STARTUP] Employee still connected → shop name restored');
        } else if (check.state == fb.EmployeeConnectionState.removed) {
          employeeRemoved = true;
          debugPrint('[STARTUP] Employee removed → notice on main screen');
        }
      }
      if (AppSession.businessName.isEmpty &&
          !employeeCheckOffline &&
          !employeeRemoved) {
        // Phone test 2026-11-07: this page used to open without the PIN
        // (anyone holding the phone got in, and every start landed here).
        // PIN first; then the invitation page.
        debugPrint(
          '[STARTUP] Employee without business → PIN → EmployeeConnectionPage',
        );
        if (!await AppSession.hasSavedUser) return const LoginPage();
        return PinLoginScreen(
          language: AppSession.language.isEmpty
              ? 'English'
              : AppSession.language,
          fullName: AppSession.fullName.isEmpty
              ? 'Employee'
              : AppSession.fullName,
          phoneNumber: AppSession.phoneNumber.isEmpty
              ? (currentUser?.phoneNumber ?? '')
              : AppSession.phoneNumber,
          openEmployeeConnection: true,
          onSuccess: () {},
        );
      }
    }

    // ═══════════════════════════════════════════════════════════════
    // STEP 6: Complete Profile → PinLoginScreen (0 Firestore reads!)
    // ═══════════════════════════════════════════════════════════════

    final hasSavedUser = await AppSession.hasSavedUser;

    if (hasSavedUser) {
      // PR 2 (owner 2026-12-04): re-open looks like App Lock — LoginPage with
      // the own number partly hidden; «ቀጥል» → PinLoginScreen (0 reads, no OTP).
      debugPrint('[STARTUP] ✅ Complete profile → LoginPage (masked) → PIN');
      return const LoginPage();
    }

    debugPrint('[STARTUP] FALLBACK → LoginPage');
    return const LoginPage();
  }
}
