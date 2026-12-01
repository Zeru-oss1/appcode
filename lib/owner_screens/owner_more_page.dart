import 'dart:async';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../core/core/app_colors.dart';
import '../services/app_session.dart';
import '../services/firebase_service.dart';
import '../models/entitlements.dart';
import '../services/entitlements_service.dart';
import '../shared/more/help/shared_help_support_card.dart';
import '../shared/more/about/shared_about_legal_card.dart';
import '../shared/more/security/shared_security_settings_card.dart';
import '../shared/more/sound/shared_sound_settings_card.dart';
import '../shared/more/language/shared_language_card.dart';
import 'more/widgets/settings_tile.dart';
import 'more/widgets/profile_section.dart';
import 'more/widgets/premium_status_card.dart';
import 'more/widgets/payment_sources_card.dart';
import 'more/widgets/account_settings_card.dart';
import 'more/widgets/donation_card.dart';
import 'more/widgets/logout_section.dart';

class OwnerMorePage extends StatefulWidget {
  final bool isAmharic;
  final String businessName;
  final String ownerName;
  final String currentLanguage;
  final ValueChanged<String> onLanguageChanged;
  final VoidCallback? onGoToHome;
  final VoidCallback? onGoToPremium;

  const OwnerMorePage({
    super.key,
    required this.isAmharic,
    required this.businessName,
    this.ownerName = 'ባለቤት',
    required this.currentLanguage,
    required this.onLanguageChanged,
    this.onGoToHome,
    this.onGoToPremium,
  });

  @override
  State<OwnerMorePage> createState() => _OwnerMorePageState();
}

class _OwnerMorePageState extends State<OwnerMorePage>
    with WidgetsBindingObserver {
  // ── EntitlementsService ──────────────────────────────────────
  final _entitlementsService = EntitlementsService();
  StreamSubscription<Entitlements>? _premiumSub;
  StreamSubscription<User?>? _premiumAuthSub;
  late final int _premiumSessionGeneration;
  late final String _premiumSessionUid;

  bool _isPremiumUser = false;
  bool _planChecking = true;
  int? _premiumDaysLeft;
  bool _premiumEndsToday = false;
  Timer? _countdownTimer;
  bool _premiumForeground = true;

  // TODO: Replace with Firebase Auth / Firestore.
  // Phone number sourced from AppSession.
  late String _phoneNumber;
  late String _ownerNameLocal;
  late String _businessNameLocal;
  String _userPaybirrId = '';
  String _shopPaybirrId = '';

  @override
  void initState() {
    super.initState();
    // TODO: Replace with Firebase Auth / Firestore.
    _ownerNameLocal = AppSession.fullName.isNotEmpty
        ? AppSession.fullName
        : widget.ownerName;
    _businessNameLocal = AppSession.businessName.isNotEmpty
        ? AppSession.businessName
        : widget.businessName;
    // No placeholder number: nobody can sign in without a phone number.
    _phoneNumber = AppSession.phoneNumber;

    _premiumSessionGeneration = AppSession.scopeGeneration;
    _premiumSessionUid =
        FirebaseAuth.instance.currentUser?.uid ?? AppSession.authUid;
    _userPaybirrId = AppSession.userPaybirrIdFor(_premiumSessionUid);
    _shopPaybirrId = AppSession.shopPaybirrIdFor(
      _premiumSessionUid,
      AppSession.businessId,
    );
    unawaited(_loadPaybirrIds());
    WidgetsBinding.instance.addObserver(this);
    try {
      _refreshPremium(rebuild: false);
      // Never trust a queued payload: re-read the latest business-scoped value.
      // Keep listening while same-session business recovery is pending.
      _premiumSub = _entitlementsService.stream.listen(
        (_) => _refreshPremium(),
        onError: (Object error, StackTrace stackTrace) {
          debugPrint('[OwnerMorePage] entitlements error: ${error.runtimeType}');
          _applyPremium(Entitlements.free);
        },
      );
      _premiumAuthSub = FirebaseAuth.instance.authStateChanges().listen(
        (_) => _refreshPremium(),
        onError: (Object error, StackTrace stackTrace) {
          debugPrint('[OwnerMorePage] auth error: ${error.runtimeType}');
          _applyPremium(Entitlements.free);
        },
      );
    } catch (e) {
      debugPrint('[OwnerMorePage] premium init failed: ${e.runtimeType}');
      _applyPremium(Entitlements.free, rebuild: false);
    }
  }

  // A surviving route must never adopt a different account/session's grant.
  bool get _hasCurrentPremiumSession =>
      _premiumSessionUid.isNotEmpty &&
      _premiumSessionGeneration == AppSession.scopeGeneration &&
      AppSession.role == 'owner' &&
      AppSession.authUid == _premiumSessionUid &&
      FirebaseAuth.instance.currentUser?.uid == _premiumSessionUid;

  Future<void> _loadPaybirrIds() async {
    try {
      final uid = _premiumSessionUid;
      if (uid.isEmpty) return;
      final generation = _premiumSessionGeneration;
      final userId = await FirebaseService.ensureUserPaybirrId(uid);
      if (!mounted || !_hasCurrentPremiumSession) return;
      if (userId.isNotEmpty) {
        unawaited(
          AppSession.cacheUserPaybirrId(uid, userId, generation: generation),
        );
      }
      final bid = AppSession.businessId;
      final shopId = bid.isNotEmpty
          ? await FirebaseService.ensureShopPaybirrId(bid, canBackfill: true)
          : '';
      if (!mounted || !_hasCurrentPremiumSession) return;
      final sameShop = AppSession.businessId == bid;
      if (sameShop && shopId.isNotEmpty) {
        unawaited(
          AppSession.cacheShopPaybirrId(
            uid,
            bid,
            shopId,
            generation: generation,
          ),
        );
      }
      final nextUserId = userId.isNotEmpty ? userId : _userPaybirrId;
      final nextShopId = !sameShop
          ? AppSession.shopPaybirrIdFor(uid, AppSession.businessId)
          : (shopId.isNotEmpty ? shopId : _shopPaybirrId);
      if (nextUserId != _userPaybirrId || nextShopId != _shopPaybirrId) {
        setState(() {
          _userPaybirrId = nextUserId;
          _shopPaybirrId = nextShopId;
        });
      }
    } catch (e) {
      debugPrint('[OwnerMorePage] loadPaybirrIds failed: ${e.runtimeType}');
    }
  }

  void _refreshPremium({bool rebuild = true}) {
    if (!mounted) return;
    try {
      final value = _hasCurrentPremiumSession
          ? AppSession.ownerPlanView.plan
          : Entitlements.free;
      _applyPremium(value, rebuild: rebuild);
    } catch (e) {
      debugPrint('[OwnerMorePage] premium refresh failed: ${e.runtimeType}');
      _applyPremium(Entitlements.free, rebuild: rebuild);
    }
  }

  void _applyPremium(Entitlements value, {bool rebuild = true}) {
    if (!mounted) return;
    final premium = value.isPremium;
    final now = DateTime.now();
    final days = _calcDaysLeft(value, now: now);
    final endsToday = _calcEndsToday(value, now: now);
    final checking = !_hasCurrentPremiumSession || AppSession.ownerPlanChecking;
    final changed =
        premium != _isPremiumUser ||
        days != _premiumDaysLeft ||
        endsToday != _premiumEndsToday ||
        checking != _planChecking;
    void update() {
      _planChecking = checking;
      _isPremiumUser = premium;
      _premiumDaysLeft = days;
      _premiumEndsToday = endsToday;
    }
    if (rebuild && changed) {
      setState(update);
    } else {
      update();
    }
    _scheduleCountdown(value);
  }

  /// Display only. This count never grants or revokes an entitlement.
  int? _calcDaysLeft(Entitlements value, {DateTime? now}) {
    final expiry = value.premiumExpiresAt;
    if (!value.isPremium || expiry == null) return null;
    final remaining = expiry.difference(now ?? DateTime.now());
    if (remaining <= Duration.zero) return 0;
    return (remaining.inMicroseconds / Duration.microsecondsPerDay).ceil();
  }

  bool _calcEndsToday(Entitlements value, {DateTime? now}) {
    final expiry = value.premiumExpiresAt;
    if (!value.isPremium || expiry == null) return false;
    final remaining = expiry.difference(now ?? DateTime.now());
    return remaining > Duration.zero && remaining <= const Duration(days: 1);
  }

  void _scheduleCountdown(Entitlements value) {
    _countdownTimer?.cancel();
    _countdownTimer = null;
    final expiry = value.premiumExpiresAt;
    if (!_premiumForeground || !value.isPremium || expiry == null) return;
    final micros = expiry.difference(DateTime.now()).inMicroseconds;
    if (micros <= 0) return;
    // Wake only at the next displayed-day boundary (or expiry), not every tick.
    final remainder = micros % Duration.microsecondsPerDay;
    final delay = remainder == 0 ? Duration.microsecondsPerDay : remainder;
    _countdownTimer = Timer(Duration(microseconds: delay), _refreshPremium);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _premiumForeground = state == AppLifecycleState.resumed;
    if (_premiumForeground) {
      _refreshPremium();
    } else {
      _countdownTimer?.cancel();
      _countdownTimer = null;
    }
  }

  Future<void> _cancelPremiumSubscription(
    StreamSubscription<dynamic>? subscription,
  ) async {
    try {
      await subscription?.cancel();
    } catch (e) {
      debugPrint('[OwnerMorePage] premium cancel failed: ${e.runtimeType}');
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _countdownTimer?.cancel();
    unawaited(_cancelPremiumSubscription(_premiumAuthSub));
    unawaited(_cancelPremiumSubscription(_premiumSub));
    super.dispose();
  }

  void _showComingSoon(String amharicText, String englishText) {
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(widget.isAmharic ? amharicText : englishText),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final isAmharic = widget.isAmharic;

    return Scaffold(
      backgroundColor: AppColors.greyBackground,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ProfileSection(
                ownerName: _ownerNameLocal,
                businessName: _businessNameLocal,
                phoneNumber: _phoneNumber,
                isAmharic: isAmharic,
                userPaybirrId: _userPaybirrId,
                shopPaybirrId: _shopPaybirrId,
                onProfileUpdated: (data) async {
                  setState(() {
                    _ownerNameLocal = data['name'] ?? _ownerNameLocal;
                    _businessNameLocal = data['business'] ?? _businessNameLocal;
                  });
                  // TODO: Replace with Firebase Auth / Firestore.
                  AppSession.fullName = _ownerNameLocal;
                  AppSession.businessName = _businessNameLocal;
                  await AppSession.save();
                },
              ),
              const SizedBox(height: 24),
              if (_planChecking)
                Text(AppSession.ownerPlanCheckingLabel(isAmharic))
              else
                PremiumStatusCard(
                  isAmharic: isAmharic,
                  isPremium: _isPremiumUser,
                  daysLeft: _premiumDaysLeft,
                  endsToday: _premiumEndsToday,
                  onTap: widget.onGoToPremium,
                ),
              const SizedBox(height: 24),
              MoreSectionTitle(isAmharic ? 'ማስተካከያ' : 'Settings'),
              SharedLanguageCard(
                isAmharic: isAmharic,
                currentLanguage: widget.currentLanguage,
                onLanguageChanged: widget.onLanguageChanged,
              ),
              const SizedBox(height: 12),
              if (!_planChecking)
                PaymentSourcesCard(
                  isAmharic: isAmharic,
                  isPremium: _isPremiumUser,
                  onGoToPremium: widget.onGoToPremium,
                ),
              const SizedBox(height: 12),
              SharedSecuritySettingsCard(isAmharic: isAmharic),
              const SizedBox(height: 12),
              SharedSoundSettingsCard(isAmharic: isAmharic),
              const SizedBox(height: 24),
              MoreSectionTitle(isAmharic ? 'እገዛ እና ድጋፍ' : 'Help & Support'),
              SharedHelpSupportCard(
                isAmharic: isAmharic,
                onComingSoon: _showComingSoon,
              ),
              const SizedBox(height: 24),
              MoreSectionTitle(isAmharic ? 'ስለ እና ህጋዊ መረጃ' : 'About & Legal'),
              SharedAboutLegalCard(
                isAmharic: isAmharic,
                onComingSoon: _showComingSoon,
              ),
              const SizedBox(height: 24),
              MoreSectionTitle(isAmharic ? 'አካውንት' : 'Account'),
              AccountSettingsCard(
                isAmharic: isAmharic,
                phoneNumber: _phoneNumber,
                onPhoneUpdated: (newPhone) async {
                  setState(() => _phoneNumber = newPhone);
                  // TODO: Replace with Firebase Auth / Firestore.
                  AppSession.phoneNumber = newPhone;
                  await AppSession.save();
                },
              ),
              const SizedBox(height: 24),
              DonationCard(isAmharic: isAmharic),
              const SizedBox(height: 24),
              // LogoutSection handles its own pushAndRemoveUntil internally.
              LogoutSection(isAmharic: isAmharic, onLoggedOut: () {}),
            ],
          ),
        ),
      ),
    );
  }
}
