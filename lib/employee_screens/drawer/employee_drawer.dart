import 'package:flutter/material.dart';
import 'package:paybirr/shared/more/about/installed_app_version.dart';
import '../../core/core/app_colors.dart';
import 'profile/employee_profile_page.dart';
import 'employee_drawer_dialogs.dart';
import '../../owner_screens/widgets/owner_session_actions.dart';

class EmployeeDrawer extends StatelessWidget {
  final String fullName;
  final String phoneNumber;
  final String shopName;
  final String ownerName;
  final String ownerPhone;
  final String? avatarUrl;
  final VoidCallback onNavigateToMore;
  final VoidCallback onResync;
  final bool isAmharic;

  const EmployeeDrawer({
    super.key,
    required this.fullName,
    required this.phoneNumber,
    required this.shopName,
    required this.ownerName,
    required this.ownerPhone,
    this.avatarUrl,
    required this.onNavigateToMore,
    required this.onResync,
    required this.isAmharic,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: MediaQuery.of(context).size.width * 0.78,
      child: Drawer(
        backgroundColor: AppColors.white,
        child: Column(
          children: [
            // ─── Header ───────────────────────────────────────────────
            Container(
              width: double.infinity,
              color: AppColors.blue,
              padding: EdgeInsets.only(
                top: MediaQuery.of(context).padding.top + 16,
                left: 20,
                right: 20,
                bottom: 20,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Close button
                  Align(
                    alignment: Alignment.topRight,
                    child: IconButton(
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      icon: const Icon(Icons.close, color: AppColors.white),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ),
                  const SizedBox(height: 8),
                  // Avatar with pencil edit icon
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      GestureDetector(
                        onTap: () {
                          if (avatarUrl != null) {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => Scaffold(
                                  backgroundColor: Colors.black,
                                  appBar: AppBar(
                                    backgroundColor: Colors.black,
                                    iconTheme: const IconThemeData(
                                      color: Colors.white,
                                    ),
                                    elevation: 0,
                                  ),
                                  body: Center(
                                    child: InteractiveViewer(
                                      child: Image.network(
                                        avatarUrl!,
                                        fit: BoxFit.contain,
                                        width: double.infinity,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            );
                          } else {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => Scaffold(
                                  backgroundColor: Colors.black,
                                  appBar: AppBar(
                                    backgroundColor: Colors.black,
                                    iconTheme: const IconThemeData(
                                      color: Colors.white,
                                    ),
                                    elevation: 0,
                                  ),
                                  body: Center(
                                    child: Container(
                                      width: 200,
                                      height: 200,
                                      decoration: BoxDecoration(
                                        color: AppColors.blue,
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: AppColors.white,
                                          width: 3,
                                        ),
                                      ),
                                      alignment: Alignment.center,
                                      child: Text(
                                        fullName.isNotEmpty ? fullName[0] : '?',
                                        style: const TextStyle(
                                          fontSize: 80,
                                          fontWeight: FontWeight.bold,
                                          color: AppColors.white,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            );
                          }
                        },
                        child: Container(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: AppColors.white,
                              width: 2,
                            ),
                          ),
                          child: CircleAvatar(
                            radius: 30,
                            backgroundColor: AppColors.white.withValues(
                              alpha: 0.2,
                            ),
                            backgroundImage: avatarUrl != null
                                ? NetworkImage(avatarUrl!)
                                : null,
                            child: avatarUrl == null
                                ? Text(
                                    fullName.isNotEmpty ? fullName[0] : '?',
                                    style: const TextStyle(
                                      fontSize: 24,
                                      fontWeight: FontWeight.bold,
                                      color: AppColors.white,
                                    ),
                                  )
                                : null,
                          ),
                        ),
                      ),
                      Positioned(
                        bottom: 0,
                        right: -4,
                        child: Material(
                          color: AppColors.white,
                          shape: const CircleBorder(),
                          elevation: 2,
                          child: InkWell(
                            onTap: () {
                              Navigator.pop(context); // Drawer ይዝጋ
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => EmployeeProfilePage(
                                    initialName: fullName,
                                    phoneNumber: phoneNumber,
                                    avatarUrl: avatarUrl,
                                  ),
                                ),
                              );
                            },
                            customBorder: const CircleBorder(),
                            child: const Padding(
                              padding: EdgeInsets.all(5.0),
                              child: Icon(
                                Icons.edit,
                                size: 14,
                                color: AppColors.blue,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // Full Name
                  Text(
                    fullName,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                      color: AppColors.white,
                    ),
                  ),
                  const SizedBox(height: 3),

                  // Phone
                  Text(
                    phoneNumber,
                    style: TextStyle(
                      fontSize: 13,
                      color: AppColors.white.withValues(alpha: 0.85),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Shop name badge
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.white,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      '🏬 ንግድ፦ $shopName',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.blue,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // ─── Menu Items ───────────────────────────────────────────
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(vertical: 8),
                children: [
                  // የንግድ መረጃ
                  ListTile(
                    leading: const Text('🏬', style: TextStyle(fontSize: 20)),
                    title: const Text(
                      'የንግድ መረጃ',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w500,
                        color: AppColors.black,
                      ),
                    ),
                    onTap: () => showShopOwnerInfoDialog(
                      context,
                      shopName: shopName,
                      ownerName: ownerName,
                      ownerPhone: ownerPhone,
                    ),
                  ),

                  // ግንኙነት አድስ
                  ListTile(
                    leading: const Text('🔄', style: TextStyle(fontSize: 20)),
                    title: const Text(
                      'ግንኙነት አድስ',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w500,
                        color: AppColors.black,
                      ),
                    ),
                    onTap: () {
                      Navigator.pop(context);
                      onResync();
                    },
                  ),

                  // ❓ እገዛ
                  // TODO (V2): ወደፊት Interactive Tutorial ሲጨመር,
                  // ቀጥታ ወደ Coach-mark screen እንዲከፍት ይቀየራል።
                  ListTile(
                    leading: const Text('❓', style: TextStyle(fontSize: 20)),
                    title: const Text(
                      'እገዛ',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w500,
                        color: AppColors.black,
                      ),
                    ),
                    onTap: () {
                      Navigator.pop(context);
                      onNavigateToMore();
                    },
                  ),

                  // Divider
                  const Divider(color: AppColors.greyLight, height: 1),

                  // O28: same two session tiles and look as the owner drawer (G1)
                  _SessionTile(
                    iconData: Icons.lock_outline_rounded,
                    iconColor: AppColors.blue,
                    iconBg: const Color(0xFFE8F0FE),
                    title: isAmharic ? 'አፑን ቆልፍ' : 'Lock app',
                    subtitle: isAmharic
                        ? 'ወደ አፑ ለመመለስ PIN ያስፈልጋል።'
                        : 'PIN needed to return.',
                    onTap: () async {
                      Navigator.pop(context);
                      await lockOwnerApp(context);
                    },
                  ),
                  const Divider(
                    height: 1,
                    indent: 56,
                    color: AppColors.greyLight,
                  ),
                  _SessionTile(
                    iconData: Icons.logout_rounded,
                    iconColor: AppColors.error,
                    iconBg: const Color(0xFFFFEBEB),
                    title: isAmharic ? 'ከአካውንት ሙሉ በሙሉ ውጣ' : 'Sign out completely',
                    onTap: () {
                      Navigator.pop(context);
                      confirmFullSignOut(
                        context,
                        isAmharic: isAmharic,
                        forEmployee: true,
                      );
                    },
                  ),
                ],
              ),
            ),

            // ─── Footer ───────────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.only(bottom: 20),
              child: Center(
                child: InstalledAppVersionText(
                  isAmharic: isAmharic,
                  withAppName: true,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppColors.greyMedium,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// Same look as the owner drawer's session tiles (owner_drawer.dart _DrawerTile).
class _SessionTile extends StatelessWidget {
  final IconData iconData;
  final Color iconColor;
  final Color iconBg;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;

  const _SessionTile({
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
