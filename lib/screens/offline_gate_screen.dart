import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../services/app_session.dart';
import '../auth_screens/login/login_page.dart';

/// OFFLINE GATE SCREEN (CRITICAL - Rule 2: Fail Closed)
/// 
/// Shown when:
/// 1. New device login requires Firestore fetch
/// 2. No network connection available
/// 3. Cannot proceed without server validation
/// 
/// User options:
/// 1. Retry (check network again)
/// 2. Logout (clear auth and start fresh)
class OfflineGateScreen extends StatelessWidget {
  final String language;
  final VoidCallback onRetry;

  const OfflineGateScreen({
    super.key,
    required this.language,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    final isAmharic = language == 'አማርኛ';

    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F5),
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // Offline icon
                Container(
                  width: 120,
                  height: 120,
                  decoration: BoxDecoration(
                    color: Colors.orange.shade100,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.cloud_off_rounded,
                    size: 60,
                    color: Colors.orange.shade700,
                  ),
                ),

                const SizedBox(height: 32),

                // Title
                Text(
                  isAmharic ? 'ምንም ኢንተርኔት የለም' : 'No Internet Connection',
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF1565C0),
                  ),
                  textAlign: TextAlign.center,
                ),

                const SizedBox(height: 16),

                // Description
                Text(
                  isAmharic
                      ? 'የእርስዎን መገለጫ ለመጫን ኢንተርኔት ግንኙነት ያስፈልጋል። እባክዎ ኢንተርኔትዎን ያረጋግጡ እና እንደገና ይሞክሩ።'
                      : 'An internet connection is required to load your profile. Please check your connection and try again.',
                  style: TextStyle(
                    fontSize: 16,
                    color: Colors.grey.shade700,
                    height: 1.5,
                  ),
                  textAlign: TextAlign.center,
                ),

                const SizedBox(height: 48),

                // Retry button
                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: ElevatedButton.icon(
                    onPressed: onRetry,
                    icon: const Icon(Icons.refresh),
                    label: Text(
                      isAmharic ? 'እንደገና ሞክር' : 'Retry',
                      style: const TextStyle(fontSize: 16),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF1565C0),
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 16),

                // Logout button
                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: OutlinedButton.icon(
                    onPressed: () => _handleLogout(context),
                    icon: const Icon(Icons.logout),
                    label: Text(
                      isAmharic ? 'ውጣ' : 'Logout',
                      style: const TextStyle(fontSize: 16),
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.red.shade700,
                      side: BorderSide(color: Colors.red.shade300),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 24),

                // Help text
                Text(
                  isAmharic
                      ? 'ችግር አለ? ወደ መግቢያ ገጽ ይውጡ እና እንደገና ይሞክሩ።'
                      : 'Having trouble? Logout and try again.',
                  style: TextStyle(
                    fontSize: 14,
                    color: Colors.grey.shade600,
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _handleLogout(BuildContext context) async {
    try {
      // Sign out from Firebase
      await FirebaseAuth.instance.signOut();

      // Clear local session
      await AppSession.clearSession();

      if (!context.mounted) return;

      // Navigate to login
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (context) => const LoginPage()),
        (route) => false,
      );
    } catch (e) {
      print('❌ Logout error: $e');
      // Still navigate to login
      if (!context.mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (context) => const LoginPage()),
        (route) => false,
      );
    }
  }
}
