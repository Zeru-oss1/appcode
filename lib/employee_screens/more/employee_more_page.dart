import 'dart:async';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../core/core/app_colors.dart';
import '../../services/app_session.dart';
import '../../services/firebase_service.dart';
import '../../services/internet_connection_monitor.dart';
import '../../shared/more/help/shared_help_support_card.dart';
import '../../shared/more/about/shared_about_legal_card.dart';
import '../../shared/more/security/shared_security_settings_card.dart';
import '../../shared/more/sound/shared_sound_settings_card.dart';
import '../../shared/more/language/shared_language_card.dart';
import 'employee_more_profile_card.dart';
import 'employee_more_section.dart';
import 'employee_more_tile.dart';
import '../../owner_screens/more/widgets/logout_section.dart';
import 'employee_more_sheets.dart';

class EmployeeMorePage extends StatefulWidget {
  // ከላይኛው ኮድ የመጡት የቋንቋ መቀበያዎች
  final bool isAmharic;
  final InternetConnectionMonitor internetMonitor;
  final String currentLanguage;
  final ValueChanged<String> onLanguageChanged;

  const EmployeeMorePage({
    super.key,
    required this.isAmharic,
    required this.internetMonitor,
    required this.currentLanguage,
    required this.onLanguageChanged,
  });

  @override
  State<EmployeeMorePage> createState() => _EmployeeMorePageState();
}

class _EmployeeMorePageState extends State<EmployeeMorePage> {
  // TODO: Replace with Firebase Auth / Firestore.
  // Profile data sourced from AppSession.
  late String _fullName;
  late String _phoneNumber;

  // Shop name: will come from AppSession.businessName once employee is connected.
  // TODO: Replace with Firebase Auth / Firestore.
  late String _shopName;
  String _userPaybirrId = '';
  String _shopPaybirrId = '';
  String _loadedShopBusinessId = '';
  late final int _sessionGeneration;
  late final String _sessionUid;

  @override
  void initState() {
    super.initState();
    // TODO: Replace with Firebase Auth / Firestore.
    _fullName = AppSession.fullName.isNotEmpty
        ? AppSession.fullName
        : (AppSession.employeeName.isNotEmpty
              ? AppSession.employeeName
              : 'አበበ ተስፋዬ');
    _phoneNumber = AppSession.phoneNumber.isNotEmpty
        ? AppSession.phoneNumber
        : '+251 91 234 5678';
    _shopName = AppSession.businessName.isNotEmpty
        ? AppSession.businessName
        : 'አቢሲኒያ ንግድ';
    _sessionGeneration = AppSession.scopeGeneration;
    _sessionUid = _resolveCurrentUid();
    final initialBid = AppSession.employeeBoundBusinessId.value;
    _userPaybirrId = AppSession.userPaybirrIdFor(_sessionUid);
    _shopPaybirrId = AppSession.shopPaybirrIdFor(_sessionUid, initialBid);
    AppSession.employeeBoundBusinessId.addListener(_onEmployeeScopeChanged);
    unawaited(_loadUserPaybirrId());
    if (initialBid.isNotEmpty) {
      unawaited(_loadShopPaybirrId(initialBid));
    }
  }

  @override
  void dispose() {
    AppSession.employeeBoundBusinessId.removeListener(_onEmployeeScopeChanged);
    super.dispose();
  }

  String _resolveCurrentUid() {
    try {
      return FirebaseAuth.instance.currentUser?.uid ?? AppSession.authUid;
    } catch (e) {
      debugPrint('[EmployeeMorePage] auth uid read failed: ${e.runtimeType}');
      return AppSession.authUid;
    }
  }

  bool _isSameEmployeeSession(String uid) =>
      mounted &&
      uid.isNotEmpty &&
      _sessionGeneration == AppSession.scopeGeneration &&
      AppSession.role == 'employee' &&
      AppSession.authUid == uid &&
      _resolveCurrentUid() == uid;

  void _onEmployeeScopeChanged() {
    if (!mounted) return;
    final uid = _sessionUid;
    final bid = AppSession.employeeBoundBusinessId.value;
    if (!_isSameEmployeeSession(uid) || bid.isEmpty) {
      _loadedShopBusinessId = '';
      if (_shopPaybirrId.isNotEmpty) {
        setState(() => _shopPaybirrId = '');
      }
      return;
    }
    if (bid == _loadedShopBusinessId && _shopPaybirrId.isNotEmpty) return;
    final cached = AppSession.shopPaybirrIdFor(uid, bid);
    if (cached != _shopPaybirrId) {
      setState(() => _shopPaybirrId = cached);
    }
    unawaited(_loadShopPaybirrId(bid));
  }

  Future<void> _loadUserPaybirrId() async {
    try {
      final uid = _sessionUid;
      if (uid.isEmpty) return;
      final userId = await FirebaseService.ensureUserPaybirrId(uid);
      if (!_isSameEmployeeSession(uid) || userId.isEmpty) return;
      unawaited(
        AppSession.cacheUserPaybirrId(
          uid,
          userId,
          generation: _sessionGeneration,
        ),
      );
      if (userId != _userPaybirrId) {
        setState(() => _userPaybirrId = userId);
      }
    } catch (e) {
      debugPrint('[EmployeeMorePage] loadUserPaybirrId failed: ${e.runtimeType}');
    }
  }

  Future<void> _loadShopPaybirrId(String bid) async {
    try {
      final uid = _sessionUid;
      if (!_isSameEmployeeSession(uid) ||
          bid.isEmpty ||
          AppSession.employeeBoundBusinessId.value != bid) {
        return;
      }
      final shopId = await FirebaseService.ensureShopPaybirrId(bid);
      if (!_isSameEmployeeSession(uid) ||
          AppSession.employeeBoundBusinessId.value != bid) {
        return;
      }
      if (shopId.isEmpty) return;
      _loadedShopBusinessId = bid;
      unawaited(
        AppSession.cacheShopPaybirrId(
          uid,
          bid,
          shopId,
          generation: _sessionGeneration,
        ),
      );
      if (shopId != _shopPaybirrId) {
        setState(() => _shopPaybirrId = shopId);
      }
    } catch (e) {
      debugPrint('[EmployeeMorePage] loadShopPaybirrId failed: ${e.runtimeType}');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.white,
      appBar: AppBar(
        title: Text(
          widget.isAmharic ? 'ተጨማሪ' : 'More',
          style: const TextStyle(
            color: AppColors.black,
            fontWeight: FontWeight.bold,
            fontSize: 19,
          ),
        ),
        centerTitle: false,
        backgroundColor: AppColors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          // የፕሮፋይል ካርድ
          EmployeeMoreProfileCard(
            fullName: _fullName,
            phoneNumber: _phoneNumber,
            internetMonitor: widget.internetMonitor,
            isAmharic: widget.isAmharic,
            userPaybirrId: _userPaybirrId,
            shopPaybirrId: _shopPaybirrId,
          ),
          const SizedBox(height: 20),
          // የቋንቋ ክፍል — shared with Owner
          SharedLanguageCard(
            isAmharic: widget.isAmharic,
            currentLanguage: widget.currentLanguage,
            onLanguageChanged: widget.onLanguageChanged,
          ),
          const SizedBox(height: 20),
          // ደህንነት — shared with Owner
          SharedSecuritySettingsCard(isAmharic: widget.isAmharic),
          // ገጽታ
          EmployeeMoreSection(
            tiles: [
              EmployeeMoreTile(
                icon: Icons.dark_mode_outlined,
                title: widget.isAmharic ? 'ገፅታ' : 'Theme',
                subtitle: widget.isAmharic ? 'በቅርቡ ይመጣል' : 'Coming soon',
                onTap: null,
              ),
            ],
          ),
          // ድምፅ — shared with Owner
          SharedSoundSettingsCard(isAmharic: widget.isAmharic),
          // እገዛ እና ድጋፍ — shared with Owner
          Padding(
            padding: const EdgeInsets.only(bottom: 10, left: 4),
            child: Text(
              widget.isAmharic ? 'እገዛ እና ድጋፍ' : 'Help & Support',
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.bold,
                color: AppColors.greyDark,
              ),
            ),
          ),
          SharedHelpSupportCard(
            isAmharic: widget.isAmharic,
            onComingSoon: (amh, eng) {
              ScaffoldMessenger.of(context)
                ..clearSnackBars()
                ..showSnackBar(
                  SnackBar(
                    content: Text(widget.isAmharic ? amh : eng),
                    behavior: SnackBarBehavior.floating,
                    duration: const Duration(seconds: 2),
                  ),
                );
            },
          ),
          const SizedBox(height: 24),
          // ስለ እና ህጋዊ መረጃ — shared with Owner
          Padding(
            padding: const EdgeInsets.only(bottom: 10, left: 4),
            child: Text(
              widget.isAmharic ? 'ስለ እና ህጋዊ መረጃ' : 'About & Legal',
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.bold,
                color: AppColors.greyDark,
              ),
            ),
          ),
          SharedAboutLegalCard(
            isAmharic: widget.isAmharic,
            onComingSoon: (amh, eng) {
              ScaffoldMessenger.of(context)
                ..clearSnackBars()
                ..showSnackBar(
                  SnackBar(
                    content: Text(widget.isAmharic ? amh : eng),
                    behavior: SnackBarBehavior.floating,
                    duration: const Duration(seconds: 2),
                  ),
                );
            },
          ),
          // የአካውንት አስተዳደር
          EmployeeMoreSection(
            tiles: [
              EmployeeMoreTile(
                icon: Icons.person_outline,
                title: widget.isAmharic
                    ? 'የአካውንት አስተዳደር'
                    : 'Account Management',
                subtitle: widget.isAmharic
                    ? 'ስልክ ቁጥር መቀየር እና አካውንት ማጥፋት'
                    : 'Manage your account',
                onTap: () => showAccountManagementSheet(
                  context,
                  isAmharic: widget.isAmharic,
                ),
              ),
            ],
          ),
          // O28: the owner's own two buttons (G1) — same look and dialog.
          const SizedBox(height: 8),
          LogoutSection(
            isAmharic: widget.isAmharic,
            onLoggedOut: () {},
            forEmployee: true,
          ),
        ],
      ),
    );
  }
}
