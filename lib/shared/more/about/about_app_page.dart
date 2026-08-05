import 'package:flutter/material.dart';

// ***** ስለ PayBirr - Employee እና Owner ገፆች ሁለቱም ይህን ይጠቀማሉ *****
class AboutAppPage extends StatelessWidget {
  final bool isAmharic;
  const AboutAppPage({super.key, required this.isAmharic});

  static const Color primaryColor = Color(0xFF0052CC);
  static const String _version = '1.0.0';

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Column(
              children: [
                Container(
                  width: 72,
                  height: 72,
                  decoration: BoxDecoration(
                    color: primaryColor.withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.account_balance_wallet_rounded,
                    color: primaryColor,
                    size: 34,
                  ),
                ),
                const SizedBox(height: 14),
                const Text(
                  'PayBirr',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 4),
                Text(
                  isAmharic ? 'ስሪት $_version' : 'Version $_version',
                  style: const TextStyle(fontSize: 12.5, color: Colors.grey),
                ),
              ],
            ),
          ),
          const SizedBox(height: 28),
          Text(
            isAmharic ? 'ስለ አፑ' : 'About',
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
          ),
          const SizedBox(height: 8),
          Text(
            isAmharic
                ? 'PayBirr የክፍያ ማሳወቂያዎችን በአንድ ቦታ ላይ አሰባስቦ ለማየት እና ሰራተኞችን ለማስተዳደር የተሰራ አፕሊኬሽን ነው። የባንክ / የቴሌብር ክፍያ መልዕክቶችን ተቀብሎ ያደራጃል፣ የሰራተኞችን ስራ ይከታተላል።'
                : 'PayBirr helps business owners collect payment notifications from banks and mobile money providers in one place, and manage their employees efficiently.',
            style: const TextStyle(
              fontSize: 13,
              height: 1.6,
              color: Color(0xFF4B5563),
            ),
          ),
          const SizedBox(height: 24),
          Text(
            isAmharic ? 'የቅጂ መብት' : 'Copyright',
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
          ),
          const SizedBox(height: 8),
          Text(
            isAmharic
                ? '© 2026 PayBirr. ሁሉም መብቶች የተጠበቁ ናቸው።'
                : '© 2026 PayBirr. All rights reserved.',
            style: const TextStyle(fontSize: 13, color: Color(0xFF4B5563)),
          ),
        ],
      ),
    );
  }
}
