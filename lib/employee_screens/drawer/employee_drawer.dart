import 'package:flutter/material.dart';
import '../../core/core/app_colors.dart';
import '../../services/app_session.dart';
import '../../auth_screens/pin_login_screen.dart';
import '../../auth_screens/login/login_page.dart';
import 'profile/employee_profile_page.dart';
import 'employee_drawer_dialogs.dart';
import '../more/employee_more_dialogs.dart';

class EmployeeDrawer extends StatelessWidget {
  final String fullName;
  final String phoneNumber;
  final String shopName;
  final String ownerName;
  final String ownerPhone;
  final String? avatarUrl;
  final VoidCallback onNavigateToMore;
  final VoidCallback onResync;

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

                  // 🧪 TEST MODE: Switch Account
                  if (const bool.fromEnvironment('dart.vm.product') == false)
                    ListTile(
                      leading: const Text('🔄', style: TextStyle(fontSize: 20)),
                      title: const Text(
                        '🧪 Switch Account (Test)',
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w500,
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
                              MaterialPageRoute(
                                builder: (_) => const LoginPage(),
                              ),
                            );
                          }
                        });
                      },
                    ),

                  // Logout
                  ListTile(
                    leading: const Icon(Icons.logout, color: AppColors.error),
                    title: const Text(
                      'ውጣ',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.error,
                      ),
                    ),
                    onTap: () =>
                        showLogoutConfirmDialog(context, onConfirmed: () {}),
                  ),
                ],
              ),
            ),

            // ─── Footer ───────────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.only(bottom: 20),
              child: Center(
                child: Text(
                  'PayBirr v1.0.0',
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
