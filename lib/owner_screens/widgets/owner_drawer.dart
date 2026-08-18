import 'package:flutter/material.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:paybirr/core/core/app_colors.dart';
import 'package:paybirr/owner_screens/widgets/owner_profile_pages.dart';
import 'package:paybirr/owner_screens/payment_premium_page.dart';
import 'package:paybirr/services/app_session.dart';
import 'package:paybirr/services/firebase_service.dart';
import 'package:paybirr/auth_screens/pin_login_screen.dart';
import 'package:paybirr/auth_screens/login/login_page.dart';

Widget buildOwnerDrawer({
  required BuildContext context,
  required bool isAmharic,
  required String ownerName,
  required String businessName,
  required VoidCallback onLogout,
  required VoidCallback onGoToPremium,
  bool isPremium = false,
}) {
  return Drawer(
    backgroundColor: AppColors.greyBackground,
    child: Column(
      children: [
        _DrawerHeader(
          ownerName: ownerName,
          businessName: businessName,
          isAmharic: isAmharic,
          isPremium: isPremium,
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 0),
            children: [
              if (!isPremium) ...[
                _UpgradeCard(isAmharic: isAmharic),
                const SizedBox(height: 8),
                Text(
                  isAmharic
                      ? 'የላቁ ሪፖርቶች፣ የሰራተኛ አስተዳደር እና ሌሎች ፕሪሚየም ባህሪያትን ክፈት።'
                      : 'Unlock premium features such as advanced reports, employee management and more.',
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.greyDark,
                    height: 1.4,
                  ),
                ),
              ] else
                const _PremiumActiveBadge(),
              const SizedBox(height: 24),
              const Divider(height: 1, color: AppColors.greyLight),
              const SizedBox(height: 8),

              // 🧪 TEST MODE: Switch Account
              if (const bool.fromEnvironment('dart.vm.product') == false)
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 2,
                  ),
                  leading: Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: AppColors.blue.withValues(alpha: 0.10),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.swap_horiz_rounded,
                      color: AppColors.blue,
                      size: 20,
                    ),
                  ),
                  title: const Text(
                    '🧪 Switch Account (Test)',
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 15,
                      color: AppColors.blue,
                    ),
                  ),
                  onTap: () {
                    Navigator.pop(context); // Close drawer
                    Navigator.of(context).pushAndRemoveUntil(
                      MaterialPageRoute(
                        builder: (_) => const Scaffold(
                          body: Center(child: CircularProgressIndicator()),
                        ),
                      ),
                      (route) => false,
                    );
                    // Delay to show loading, then navigate to login
                    Future.delayed(const Duration(milliseconds: 500), () {
                      if (context.mounted) {
                        Navigator.of(context).pushReplacement(
                          MaterialPageRoute(builder: (_) => const LoginPage()),
                        );
                      }
                    });
                  },
                ),

              _LogoutTile(isAmharic: isAmharic, onLogout: onLogout),
            ],
          ),
        ),
        // ─── Version (Bottom Aligned) ───────────────────────────────
        const Divider(height: 1, color: AppColors.greyLight),
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 16),
          child: Column(
            children: [
              Text(
                'PayBirr',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: AppColors.greyMedium,
                ),
              ),
              SizedBox(height: 2),
              Text(
                'Version 1.0.0',
                style: TextStyle(fontSize: 11.5, color: AppColors.greyMedium),
              ),
              SizedBox(height: 2),
              Text(
                '© 2026 PayBirr',
                style: TextStyle(fontSize: 11, color: AppColors.greyMedium),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

// ─── Header ────────────────────────────────────────────────────────────────

class _DrawerHeader extends StatefulWidget {
  final String ownerName;
  final String businessName;
  final bool isAmharic;
  final bool isPremium;

  const _DrawerHeader({
    required this.ownerName,
    required this.businessName,
    required this.isAmharic,
    required this.isPremium,
  });

  @override
  State<_DrawerHeader> createState() => _DrawerHeaderState();
}

class _DrawerHeaderState extends State<_DrawerHeader> {
  bool _isConnected = true;

  @override
  void initState() {
    super.initState();
    _checkConnectivity();
    Connectivity().onConnectivityChanged.listen((results) {
      if (mounted) {
        setState(() {
          _isConnected = results.any((r) => r != ConnectivityResult.none);
        });
      }
    });
  }

  Future<void> _checkConnectivity() async {
    final results = await Connectivity().checkConnectivity();
    if (mounted) {
      setState(() {
        _isConnected = results.any((r) => r != ConnectivityResult.none);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.only(top: 52, left: 24, right: 16, bottom: 20),
      decoration: BoxDecoration(
        color: AppColors.blue,
        borderRadius: const BorderRadius.only(
          bottomLeft: Radius.circular(20),
          bottomRight: Radius.circular(20),
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.blue.withValues(alpha: 0.20),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Stack(
                children: [
                  GestureDetector(
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => ProfileViewPage(
                          ownerName: widget.ownerName,
                          businessName: widget.businessName,
                          isAmharic: widget.isAmharic,
                        ),
                      ),
                    ),
                    child: Container(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: AppColors.white, width: 2),
                      ),
                      child: CircleAvatar(
                        radius: 35,
                        backgroundColor: AppColors.white.withValues(
                          alpha: 0.18,
                        ),
                        child: Text(
                          widget.ownerName.isNotEmpty
                              ? widget.ownerName[0].toUpperCase()
                              : '?',
                          style: const TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.bold,
                            color: AppColors.white,
                          ),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    right: 0,
                    bottom: 0,
                    child: GestureDetector(
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => ProfileEditPage(
                            ownerName: widget.ownerName,
                            businessName: widget.businessName,
                            isAmharic: widget.isAmharic,
                          ),
                        ),
                      ),
                      child: Container(
                        padding: const EdgeInsets.all(5),
                        decoration: BoxDecoration(
                          color: AppColors.white,
                          shape: BoxShape.circle,
                          border: Border.all(color: AppColors.blue, width: 1.5),
                        ),
                        child: const Icon(
                          Icons.edit_outlined,
                          color: AppColors.blue,
                          size: 13,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const Spacer(),
              IconButton(
                icon: const Icon(Icons.close, color: AppColors.white, size: 22),
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              const Icon(
                Icons.storefront_rounded,
                color: AppColors.white,
                size: 18,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  widget.businessName,
                  style: const TextStyle(
                    color: AppColors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Icon(
                Icons.person_rounded,
                color: AppColors.white.withValues(alpha: 0.75),
                size: 16,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  widget.ownerName,
                  style: TextStyle(
                    color: AppColors.white.withValues(alpha: 0.75),
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // ─── Bottom row: [status dot + Connected] ──→ [Free/Premium badge] ───
          Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: _isConnected
                      ? AppColors.success
                      : AppColors.error.withValues(alpha: 0.65),
                ),
              ),
              const SizedBox(width: 6),
              Text(
                _isConnected
                    ? (widget.isAmharic ? 'ተገናኝቷል' : 'Connected')
                    : (widget.isAmharic ? 'በማገናኘት ላይ...' : 'Connecting...'),
                style: const TextStyle(
                  color: AppColors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const Spacer(),
              if (!widget.isPremium)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.white.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: AppColors.white.withValues(alpha: 0.35),
                      width: 1,
                    ),
                  ),
                  child: Text(
                    widget.isAmharic ? 'ነጻ ተጠቃሚ' : 'Free User',
                    style: const TextStyle(
                      color: AppColors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                )
              else
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.pending.withValues(alpha: 0.20),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: AppColors.pending.withValues(alpha: 0.60),
                      width: 1,
                    ),
                  ),
                  child: Text(
                    widget.isAmharic ? '⭐ ፕሪሚየም ተጠቃሚ' : '⭐ Premium user',
                    style: TextStyle(
                      color: AppColors.pending.withValues(alpha: 0.85),
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

// ─── Upgrade Card ──────────────────────────────────────────────────────────

class _UpgradeCard extends StatelessWidget {
  final bool isAmharic;

  const _UpgradeCard({required this.isAmharic});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(14),
      child: Ink(
        decoration: BoxDecoration(
          color: AppColors.blue,
          borderRadius: BorderRadius.circular(14),
          boxShadow: [
            BoxShadow(
              color: AppColors.blue.withValues(alpha: 0.28),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () {
            Navigator.pop(context);
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => PaymentPremiumPage(isAmharic: isAmharic),
              ),
            );
          },
          child: SizedBox(
            height: 58,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  const Icon(
                    Icons.workspace_premium_rounded,
                    color: AppColors.white,
                    size: 22,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      isAmharic ? ' ፕሪሚየም ክፈት' : ' Upgrade to Premium',
                      style: const TextStyle(
                        color: AppColors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const Icon(
                    Icons.chevron_right_rounded,
                    color: AppColors.white,
                    size: 22,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ─── Premium Active Badge ──────────────────────────────────────────────────

class _PremiumActiveBadge extends StatelessWidget {
  const _PremiumActiveBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.pending.withValues(alpha: 0.10),
        border: Border.all(color: AppColors.pending, width: 1.5),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.star_rounded, color: AppColors.pending, size: 16),
          const SizedBox(width: 6),
          Text(
            'Premium Active',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.bold,
              color: AppColors.pending,
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Logout Tile ───────────────────────────────────────────────────────────

class _LogoutTile extends StatelessWidget {
  final bool isAmharic;
  final VoidCallback onLogout;

  const _LogoutTile({required this.isAmharic, required this.onLogout});

  void _confirm(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          isAmharic ? 'ከአካውንት ውጣ' : 'Logout',
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
        ),
        content: Text(
          isAmharic
              ? 'ከአካውንትዎ መውጣት ይፈልጋሉ?'
              : 'Are you sure you want to logout?',
          style: const TextStyle(fontSize: 14, color: AppColors.greyDark),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(
              isAmharic ? 'ሰርዝ' : 'Cancel',
              style: const TextStyle(color: AppColors.greyDark),
            ),
          ),
          TextButton(
            onPressed: () async {
              Navigator.pop(ctx); // close dialog
              Navigator.pop(context); // close drawer

              // ✅ Clear both AppSession AND Firebase
              await AppSession.clearSession();
              await FirebaseService.signOut();

              if (context.mounted) {
                Navigator.of(context).pushAndRemoveUntil(
                  MaterialPageRoute(
                    builder: (_) => PinLoginScreen(
                      language: AppSession.language,
                      onSuccess: () {},
                    ),
                  ),
                  (route) => false,
                );
              }
            },
            child: Text(
              isAmharic ? 'አዎ፣ ውጣ' : 'Yes, Logout',
              style: const TextStyle(
                color: AppColors.error,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      leading: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          color: AppColors.error.withValues(alpha: 0.10),
          shape: BoxShape.circle,
        ),
        child: const Icon(
          Icons.logout_rounded,
          color: AppColors.error,
          size: 20,
        ),
      ),
      title: Text(
        isAmharic ? 'ከአካውንት ውጣ' : 'Logout',
        style: const TextStyle(
          fontWeight: FontWeight.w600,
          fontSize: 15,
          color: AppColors.error,
        ),
      ),
      onTap: () => _confirm(context),
    );
  }
}
