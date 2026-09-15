import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../services/app_session.dart';
import '../auth_screens/login/login_page.dart';

/// SECURITY ERROR SCREEN (CRITICAL - Rule 2: Fail Closed)
/// 
/// Shown when server-side validation fails:
/// - USER_DELETED: User document doesn't exist
/// - USER_DEACTIVATED: User marked as inactive
/// - BUSINESS_DELETED: Owner's business was deleted
/// - EMPLOYEE_REMOVED: Employee was removed from business
/// - NO_BUSINESS_CONNECTION: Employee has no business link
class SecurityErrorScreen extends StatelessWidget {
  final String language;
  final String reason;

  const SecurityErrorScreen({
    super.key,
    required this.language,
    required this.reason,
  });

  @override
  Widget build(BuildContext context) {
    final isAmharic = language == 'አማርኛ';
    final errorInfo = _getErrorInfo(isAmharic);

    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F5),
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // Error icon
                Container(
                  width: 120,
                  height: 120,
                  decoration: BoxDecoration(
                    color: Colors.red.shade100,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    errorInfo['icon'] as IconData,
                    size: 60,
                    color: Colors.red.shade700,
                  ),
                ),

                const SizedBox(height: 32),

                // Title
                Text(
                  errorInfo['title'] as String,
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFFD32F2F),
                  ),
                  textAlign: TextAlign.center,
                ),

                const SizedBox(height: 16),

                // Description
                Text(
                  errorInfo['description'] as String,
                  style: TextStyle(
                    fontSize: 16,
                    color: Colors.grey.shade700,
                    height: 1.5,
                  ),
                  textAlign: TextAlign.center,
                ),

                const SizedBox(height: 48),

                // Return to Login button
                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: ElevatedButton.icon(
                    onPressed: () => _handleReturnToLogin(context),
                    icon: const Icon(Icons.login),
                    label: Text(
                      isAmharic ? 'ወደ መግቢያ ተመለስ' : 'Return to Login',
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

                const SizedBox(height: 24),

                // Help text
                if (reason == 'EMPLOYEE_REMOVED' || reason == 'BUSINESS_DELETED')
                  Text(
                    isAmharic
                        ? 'ለበለጠ መረጃ የቢዝነስ ባለቤቱን ያነጋግሩ።'
                        : 'Please contact the business owner for more information.',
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

  Map<String, dynamic> _getErrorInfo(bool isAmharic) {
    switch (reason) {
      case 'USER_DELETED':
        return {
          'icon': Icons.person_off_rounded,
          'title': isAmharic ? 'መለያ አልተገኘም' : 'Account Not Found',
          'description': isAmharic
              ? 'የእርስዎ መለያ ተሰርዟል ወይም አይገኝም። እባክዎ እንደገና ይመዝገቡ።'
              : 'Your account has been deleted or does not exist. Please register again.',
        };

      case 'USER_DEACTIVATED':
        return {
          'icon': Icons.block_rounded,
          'title': isAmharic ? 'መለያ ተዘግቷል' : 'Account Deactivated',
          'description': isAmharic
              ? 'የእርስዎ መለያ ተዘግቷል። ለበለጠ መረጃ ድጋፍን ያነጋግሩ።'
              : 'Your account has been deactivated. Please contact support for more information.',
        };

      case 'BUSINESS_DELETED':
        return {
          'icon': Icons.store_rounded,
          'title': isAmharic ? 'ንግድ ተሰርዟል' : 'Business Deleted',
          'description': isAmharic
              ? 'የቢዝነስ መለያው ተሰርዟል። እባክዎ ለበለጠ መረጃ ባለቤቱን ያነጋግሩ።'
              : 'The business account has been deleted. Please contact the owner for more information.',
        };

      case 'EMPLOYEE_REMOVED':
        return {
          'icon': Icons.person_remove_rounded,
          'title': isAmharic ? 'ከንግድ ተወግደዋል' : 'Removed from Business',
          'description': isAmharic
              ? 'ከንግዱ ተወግደዋል። ለበለጠ መረጃ የቢዝነስ ባለቤቱን ያነጋግሩ።'
              : 'You have been removed from the business. Please contact the business owner for more information.',
        };

      case 'NO_BUSINESS_CONNECTION':
        return {
          'icon': Icons.link_off_rounded,
          'title': isAmharic ? 'ምንም ንግድ የለም' : 'No Business Connection',
          'description': isAmharic
              ? 'ከንግድ ጋር አልተገናኙም። እባክዎ የቢዝነስ ባለቤትን እንዲጋብዝዎት ይጠይቁ።'
              : 'You are not connected to any business. Please ask a business owner to invite you.',
        };

      case 'NETWORK_ERROR':
        return {
          'icon': Icons.error_outline_rounded,
          'title': isAmharic ? 'ግንኙነት ስህተት' : 'Connection Error',
          'description': isAmharic
              ? 'የእርስዎን መለያ ማረጋገጥ አልተቻለም። እባክዎ ኢንተርኔትዎን ያረጋግጡ እና እንደገና ይግቡ።'
              : 'Could not verify your account. Please check your internet connection and try again.',
        };

      default:
        return {
          'icon': Icons.warning_rounded,
          'title': isAmharic ? 'የመግቢያ ስህተት' : 'Access Error',
          'description': isAmharic
              ? 'የእርስዎን መለያ ማረጋገጥ አልተቻለም። እባክዎ እንደገና ይግቡ።'
              : 'Could not verify your account. Please try logging in again.',
        };
    }
  }

  Future<void> _handleReturnToLogin(BuildContext context) async {
    try {
      // Sign out from Firebase
      await FirebaseAuth.instance.signOut();

      // Clear local session (security breach - wipe everything)
      await AppSession.deleteAccount();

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
