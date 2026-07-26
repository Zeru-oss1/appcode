import 'package:flutter/material.dart';
import '../../shared_widgets/more_menu_tile.dart';

void showEmployeeProfileSheet(
  BuildContext context, {
  required bool isAmharic,
  required String employeeName,
  required String employeePhone,
  required VoidCallback onLogout,
}) {
  showModalBottomSheet(
    context: context,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (context) => Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Column(
              children: [
                const CircleAvatar(
                  radius: 32,
                  backgroundColor: Color(0xFF0052CC),
                  child: Icon(Icons.badge, color: Colors.white, size: 30),
                ),
                const SizedBox(height: 10),
                Text(
                  employeeName,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  '+251 $employeePhone',
                  style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          MoreMenuTile(
            icon: Icons.lock_reset,
            title: isAmharic ? 'የይለፍ ቃል ቀይር' : 'Change PIN',
            onTap: () {
              Navigator.pop(context);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    isAmharic
                        ? 'ይህ ባህሪ በቅርቡ ይመጣል'
                        : 'This feature is coming soon',
                  ),
                  behavior: SnackBarBehavior.floating,
                ),
              );
            },
          ),
          MoreMenuTile(
            icon: Icons.logout,
            title: isAmharic ? 'ውጣ' : 'Logout',
            onTap: () {
              Navigator.pop(context);
              onLogout();
            },
          ),
        ],
      ),
    ),
  );
}
