import 'package:flutter/material.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:paybirr/core/core/app_colors.dart';
import 'package:paybirr/owner_screens/widgets/owner_profile_pages.dart';
import 'package:paybirr/owner_screens/payment_premium_page.dart';
import 'package:paybirr/services/app_session.dart';
import 'package:paybirr/services/account_switch_service.dart';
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
    backgroundColor: AppColors.white,
    child: Column(
      children: [
        _DrawerHeader(
          ownerName: ownerName,
          businessName: businessName,
          isAmharic: isAmharic,
          isPremium: isPremium,
        ),

        // ── Menu items ────────────────────────────────────────────────
        Expanded(
          child: ListView(
            padding: const EdgeInsets.symmetric(vertical: 8),
            children: [
              // ── Upgrade row (not premium only) ──────────────────────
              if (!isPremium) ...[
                _PremiumUpgradeTile(isAmharic: isAmharic),
                const SizedBox(height: 4),
              ],

              // ── Switch account (test mode only) ─────────────────────
              if (const bool.fromEnvironment('dart.vm.product') == false) ...[
                _DrawerTile(
                  iconData: Icons.swap_horiz_rounded,
                  iconColor: AppColors.blue,
                  iconBg: Color(0xFFE8F0FE),
                  title: 'Switch Account',
                  subtitle: '🧪 Test mode',
                  onTap: () async {
                    Navigator.pop(context);
                    // QA tile: tear down the Firebase Auth session AND this
                    // account's local state (PIN, authUid, phone, role,
                    // business) so the next login must go through a real
                    // OTP as a different account. Firestore data untouched.
                    await AccountSwitchService.switchAccount();
                    if (context.mounted) {
                      Navigator.of(context).pushAndRemoveUntil(
                        MaterialPageRoute(builder: (_) => const LoginPage()),
                        (route) => false,
                      );
                    }
                  },
                ),
                const Divider(
                  height: 1,
                  indent: 56,
                  color: AppColors.greyLight,
                ),
              ],

              // ── Logout ──────────────────────────────────────────────
              _DrawerTile(
                iconData: Icons.logout_rounded,
                iconColor: AppColors.error,
                iconBg: Color(0xFFFFEBEB),
                title: isAmharic ? 'ከአካውንት ውጣ' : 'Logout',
                onTap: () => _showLogoutDialog(
                  context,
                  isAmharic: isAmharic,
                  onLogout: onLogout,
                ),
              ),
            ],
          ),
        ),

        // ── Footer ────────────────────────────────────────────────────
        const Divider(height: 1, color: AppColors.greyLight),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Text(
            'PayBirr  ·  v1.0.0',
            style: const TextStyle(
              fontSize: 11.5,
              color: AppColors.greyMedium,
              letterSpacing: 0.3,
            ),
          ),
        ),
      ],
    ),
  );
}

// ─── Logout dialog (extracted) ─────────────────────────────────────────────

void _showLogoutDialog(
  BuildContext context, {
  required bool isAmharic,
  required VoidCallback onLogout,
}) {
  showDialog(
    context: context,
    builder: (ctx) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Text(
        isAmharic ? 'ከአካውንት ውጣ' : 'Logout',
        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
      ),
      content: Text(
        isAmharic ? 'ከአካውንትዎ መውጣት ይፈልጋሉ?' : 'Are you sure you want to logout?',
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
            Navigator.pop(ctx);
            Navigator.pop(context);
            // SAME-DEVICE SESSION LOCK (not a full account sign-out):
            // Firebase Auth is intentionally left signed in so a returning
            // trusted device can skip OTP. Only the in-app session
            // (AppSession) is cleared. Route through LoginPage (phone
            // number entry) - LoginPage itself detects the same trusted
            // account/device and skips straight to PinLoginScreen without
            // sending a real OTP. This matches the employee logout flow
            // (see employee_more_dialogs.dart).
            await AppSession.clearSession();
            if (context.mounted) {
              Navigator.of(context).pushAndRemoveUntil(
                MaterialPageRoute(builder: (_) => const LoginPage()),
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

// ─── Premium Upgrade Tile ──────────────────────────────────────────────────

class _PremiumUpgradeTile extends StatelessWidget {
  final bool isAmharic;
  const _PremiumUpgradeTile({required this.isAmharic});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () {
        Navigator.pop(context);
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => PaymentPremiumPage(isAmharic: isAmharic),
          ),
        );
      },
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          // ✨ Premium gradient background
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              AppColors.premiumLight,
              AppColors.premiumLight.withValues(alpha: 0.85),
            ],
          ),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: AppColors.premium.withValues(alpha: 0.40),
            width: 1.5,
          ),
          // ✨ Subtle shadow for depth
          boxShadow: [
            BoxShadow(
              color: AppColors.premium.withValues(alpha: 0.15),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          children: [
            // ✨ Icon circle - similar to other drawer tiles
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    AppColors.premium,
                    AppColors.premium.withValues(alpha: 0.85),
                  ],
                ),
                borderRadius: BorderRadius.circular(12),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.premium.withValues(alpha: 0.30),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: const Icon(
                Icons.workspace_premium_rounded,
                color: AppColors.white,
                size: 20,
              ),
            ),
            const SizedBox(width: 16),
            // Title + subtitle
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isAmharic ? 'ወደ ፕሪሚየም ያሳድጉ' : 'Upgrade to Premium',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: AppColors.premium,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    isAmharic ? 'የላቁ ባህሪያትን ክፈት' : 'Unlock advanced features',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.premium.withValues(alpha: 0.75),
                    ),
                  ),
                ],
              ),
            ),
            const Icon(
              Icons.chevron_right_rounded,
              color: AppColors.premium,
              size: 20,
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Drawer Tile (Telegram-style) ──────────────────────────────────────────

class _DrawerTile extends StatelessWidget {
  final IconData iconData;
  final Color iconColor;
  final Color iconBg;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;

  const _DrawerTile({
    required this.iconData,
    required this.iconColor,
    required this.iconBg,
    required this.title,
    required this.onTap,
    this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          children: [
            // Colored icon container
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: iconBg,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(iconData, color: iconColor, size: 20),
            ),
            const SizedBox(width: 16),
            // Title + subtitle
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: AppColors.black,
                    ),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 1),
                    Text(
                      subtitle!,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.greyDark,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const Icon(
              Icons.chevron_right_rounded,
              color: AppColors.greyLight,
              size: 20,
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Header (Telegram-style: gradient + avatar + info) ────────────────────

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
    final topPad = MediaQuery.of(context).padding.top;
    return GestureDetector(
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
        width: double.infinity,
        padding: EdgeInsets.only(
          top: topPad + 20,
          left: 20,
          right: 16,
          bottom: 18,
        ),
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [AppColors.blue, Color(0xFF0D47A1)],
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Top row: avatar + close ──────────────────────────────
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Avatar
                Stack(
                  children: [
                    Container(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: AppColors.white.withValues(alpha: 0.70),
                          width: 2.5,
                        ),
                      ),
                      child: CircleAvatar(
                        radius: 32,
                        backgroundColor: AppColors.white.withValues(
                          alpha: 0.18,
                        ),
                        child: Text(
                          widget.ownerName.isNotEmpty
                              ? widget.ownerName[0].toUpperCase()
                              : '?',
                          style: const TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.bold,
                            color: AppColors.white,
                          ),
                        ),
                      ),
                    ),
                    // Edit pencil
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
                          padding: const EdgeInsets.all(4),
                          decoration: const BoxDecoration(
                            color: AppColors.white,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.edit_outlined,
                            color: AppColors.blue,
                            size: 11,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),

                const Spacer(),

                // Close
                GestureDetector(
                  onTap: () => Navigator.pop(context),
                  child: Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: AppColors.white.withValues(alpha: 0.15),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.close,
                      color: AppColors.white,
                      size: 18,
                    ),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 14),

            // ── Business name + premium badge ────────────────────────
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Text(
                    widget.businessName,
                    style: const TextStyle(
                      color: AppColors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.2,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                // Premium: ★ badge only (icon-only — as decided)
                if (widget.isPremium) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      // ✨ Elegant gold gradient
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          AppColors.premiumLight,
                          AppColors.premiumLight.withValues(alpha: 0.90),
                        ],
                      ),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: AppColors.premium.withValues(alpha: 0.50),
                        width: 1.5,
                      ),
                      // ✨ Subtle glow effect
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.premium.withValues(alpha: 0.25),
                          blurRadius: 6,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: const [
                        Icon(
                          Icons.star_rounded,
                          color: AppColors.premium,
                          size: 14,
                        ),
                        SizedBox(width: 3),
                        Text(
                          'PRO',
                          style: TextStyle(
                            color: AppColors.premium,
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),

            const SizedBox(height: 3),

            // ── Owner name ───────────────────────────────────────────
            Text(
              widget.ownerName,
              style: TextStyle(
                color: AppColors.white.withValues(alpha: 0.72),
                fontSize: 13,
                fontWeight: FontWeight.w400,
              ),
              overflow: TextOverflow.ellipsis,
            ),

            const SizedBox(height: 12),

            // ── Status row ───────────────────────────────────────────
            Row(
              children: [
                Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: _isConnected
                        ? AppColors.success
                        : AppColors.error.withValues(alpha: 0.85),
                  ),
                ),
                const SizedBox(width: 5),
                Text(
                  _isConnected
                      ? (widget.isAmharic ? 'ተገናኝቷል' : 'Connected')
                      : (widget.isAmharic ? 'ኢንተርኔት የለም' : 'No Internet'),
                  style: TextStyle(
                    color: AppColors.white.withValues(alpha: 0.80),
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
