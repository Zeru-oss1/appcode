import 'package:flutter/material.dart';
import '../core/core/app_colors.dart';
import '../services/app_session.dart';
import '../services/firebase_service.dart';
import 'login/login_page.dart';
import '../owner_screens/owner_dashboard/owner_dashboard_page.dart';
import '../employee_screens/employee_connection/employee_connection_page.dart';

/// RoleSelectionPage is only reached in FLOW A (new user, after ProfileSetupScreen).
/// It saves the chosen role to AppSession then navigates:
///   owner    → OwnerDashboardPage (registers business name)
///   employee → EmployeeConnectionPage (MANDATORY — businessName is set here)
///
/// FLOW B (returning user) never reaches this page.
class RoleSelectionPage extends StatefulWidget {
  final String language;
  final String fullName;
  final String phoneNumber;

  const RoleSelectionPage({
    super.key,
    required this.language,
    required this.fullName,
    required this.phoneNumber,
  });

  @override
  State<RoleSelectionPage> createState() => _RoleSelectionPageState();
}

class _RoleSelectionPageState extends State<RoleSelectionPage> {
  String? selectedRole;
  // Role is being saved: Continue and back are ignored meanwhile.
  bool _saving = false;

  final Map<String, Map<String, String>> pageTexts = {
    'አማርኛ': {
      'title': 'ሚናዎን ይምረጡ',
      'owner': 'የቢዝነስ ባለቤት ነኝ',
      'owner_desc': 'ንግድዎን ይመዝግቡ፣ ቢዝነስዎን እና ሰራተኞችን ያስተዳድሩ',
      'employee': 'ሰራተኛ ነኝ',
      'employee_desc':
          'በንግድ ባለቤቱ ተመዘገበው። ሂሳብዎን ያስተዳድሩ እና  የክፍያ ማረጋገጫ ስራዎችን ይስሩ',
      'continue_btn': 'ቀጥሉ',
      'error': 'እባክዎ ከመቀጠልዎ በፊት ሚናዎን ይምረጡ!',
    },
    'English': {
      'title': 'Choose Your Role',
      'owner': 'I am a Business Owner',
      'owner_desc':
          'Register your business, and manage your operations and employees',
      'employee': 'I am an Employee',
      'employee_desc':
          "Registered by the business owner. Manage your account and perform payment verification tasks.",
      'continue_btn': 'Continue',
      'error': 'Please select a role before continuing!',
    },
  };

  Future<void> _onContinuePressed() async {
    if (_saving) return;
    if (selectedRole == null) {
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(
            content: Text(
              pageTexts[widget.language]!['error']!,
              style: const TextStyle(color: AppColors.white),
            ),
            backgroundColor: AppColors.black,
            behavior: SnackBarBehavior.floating,
          ),
        );
      return;
    }

    final am = widget.language == 'አማርኛ';
    final user = FirebaseService.currentUser;
    if (user == null) {
      _showSnack(am ? 'እባክዎ እንደገና ይግቡ' : 'Please sign in again');
      return;
    }
    setState(() => _saving = true);
    try {
      // Owner 2026-11-07: only a check here; the role becomes final when
      // the shop is created / an invitation is accepted.
      final choice = await FirebaseService.checkRoleChoice(
        user.uid,
        selectedRole!,
      );
      if (!mounted) return;
      switch (choice.state) {
        case RoleChoiceState.saved:
          await _continueAs(selectedRole!);
        case RoleChoiceState.otherRole:
          // One number = one role (owner 2026-11-07): the server role stays.
          final next = await _askRoleTaken(choice.serverRole, am);
          if (!mounted) return;
          if (next == 'continue') {
            setState(() => selectedRole = choice.serverRole);
            await _continueAs(choice.serverRole);
          } else if (next == 'signOut') {
            await _signOutToLogin(am);
          }
        case RoleChoiceState.network:
          _showSnack(
            am
                ? 'ኢንተርኔት ደካማ ነው ወይም የለም። እባክዎ ኔትዎርክዎን አስተካክለው እንደገና ይሞክሩ።'
                : 'Weak or no internet. Please check your network and try again.',
          );
        case RoleChoiceState.refused:
          _showSnack(
            am
                ? 'ሚናውን ማስቀመጥ አልተቻለም (ኮድ ${choice.code})። እባክዎ ይህን ኮድ ለድጋፍ ይንገሩ።'
                : 'The role could not be saved (code ${choice.code}). Please tell support this code.',
          );
      }
    } catch (e) {
      debugPrint('[RoleSelection] continue failed: ${e.runtimeType}');
      if (!mounted) return;
      _showSnack(
        am
            ? 'ስህተት አጋጥሟል፣ እባክዎ እንደገና ይሞክሩ!'
            : 'Error occurred, please try again!',
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _showSnack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(text, style: const TextStyle(color: AppColors.white)),
          backgroundColor: AppColors.black,
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  /// The role is saved on the server; keep it locally and open its flow.
  Future<void> _continueAs(String role) async {
    AppSession.role = role;
    AppSession.fullName = widget.fullName;
    AppSession.phoneNumber = widget.phoneNumber;
    AppSession.language = widget.language;
    // ✅ authUid is already set in ProfileSetupScreen, preserve it here
    await AppSession.save();
    if (!mounted) return;
    if (role == 'owner') {
      // FLOW A owner: OwnerDashboardPage collects businessName then saves it.
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => OwnerDashboardPage(
            language: widget.language,
            ownerName: widget.fullName,
          ),
        ),
      );
    } else if (role == 'employee') {
      // FLOW A employee: EmployeeConnectionPage is MANDATORY.
      // It is the only place businessName is discovered (via Firestore invitation).
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => EmployeeConnectionPage(
            language: widget.language,
            employeeName: widget.fullName,
            employeePhone: widget.phoneNumber,
          ),
        ),
      );
    }
  }

  /// 'continue' (as the server role) · 'signOut' · null (stay here).
  Future<String?> _askRoleTaken(String serverRole, bool am) {
    final asOwner = serverRole == 'owner';
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(am ? 'ይህ ቁጥር ሚና አለው' : 'This number already has a role'),
        content: Text(
          am
              ? (asOwner
                    ? 'ይህ ስልክ ቁጥር በባለቤትነት ተመዝግቧል። በህጉ መሰረት አንድ ስልክ ቁጥር አንድ ሚና ብቻ ነው፤ ሰራተኛ መሆን አይችሉም። ሰራተኛ ለመሆን ሌላ ስልክ ቁጥር ይጠቀሙ።'
                    : 'ይህ ስልክ ቁጥር በሰራተኛነት ተመዝግቧል። በህጉ መሰረት አንድ ስልክ ቁጥር አንድ ሚና ብቻ ነው፤ ባለቤት መሆን አይችሉም። ሱቅ ለመክፈት ሌላ ስልክ ቁጥር ይጠቀሙ።')
              : (asOwner
                    ? 'This phone number is registered as an owner. One number has one role only, so it cannot be an employee. Use another number to work as an employee.'
                    : 'This phone number is registered as an employee. One number has one role only, so it cannot be an owner. Use another number to run a shop.'),
          style: const TextStyle(height: 1.45),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop('signOut'),
            child: Text(am ? 'ከአካውንቱ ውጣ' : 'Sign out'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop('continue'),
            child: Text(
              am
                  ? (asOwner ? 'እንደ ባለቤት ቀጥል' : 'እንደ ሰራተኛ ቀጥል')
                  : (asOwner ? 'Continue as owner' : 'Continue as employee'),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _signOutToLogin(bool am) async {
    final result = await AppSession.signOutFully();
    if (!mounted) return;
    if (!result.firebaseSignedOut) {
      _showSnack(
        am
            ? 'መውጣት አልተቻለም። እባክዎ እንደገና ይሞክሩ።'
            : 'Could not sign out. Please try again.',
      );
      return;
    }
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginPage()),
      (route) => false,
    );
  }

  Widget _buildRoleCard({
    required String title,
    required String description,
    required IconData icon,
    required String roleValue,
  }) {
    final isSelected = selectedRole == roleValue;

    return GestureDetector(
      onTap: () => setState(() => selectedRole = roleValue),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: isSelected
              ? AppColors.blue.withValues(alpha: 0.05)
              : AppColors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected ? AppColors.blue : AppColors.greyLight,
            width: isSelected ? 2 : 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: isSelected
                  ? AppColors.blue.withValues(alpha: 0.15)
                  : AppColors.black.withValues(alpha: 0.04),
              blurRadius: isSelected ? 20 : 10,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: isSelected
                    ? AppColors.blue
                    : AppColors.blue.withValues(alpha: 0.08),
                shape: BoxShape.circle,
              ),
              child: Icon(
                icon,
                size: 26,
                color: isSelected ? AppColors.white : AppColors.blue,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: isSelected ? AppColors.blue : AppColors.black,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    description,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AppColors.greyDark,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              isSelected ? Icons.check_circle : Icons.circle_outlined,
              color: isSelected ? AppColors.blue : AppColors.greyMedium,
              size: 24,
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final texts = pageTexts[widget.language]!;
    return PopScope(
      canPop: false,
      // Back goes to the phone-number screen (e.g. an employee removed by
      // the owner had no way out). Firebase stays signed in: the same number
      // on this device asks only the PIN (LoginPage trusted-device check)
      // and lands back here; any other number needs a real OTP.
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        _backToPhoneEntry();
      },
      child: _buildScaffold(texts),
    );
  }

  void _backToPhoneEntry() {
    if (_saving) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginPage()),
      (route) => false,
    );
  }

  Widget _buildScaffold(Map<String, String> texts) {
    return Scaffold(
      backgroundColor: AppColors.white,
      body: Stack(
        children: [
          Positioned(
            top: -120,
            left: -60,
            right: -60,
            child: Container(
              height: 320,
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  colors: [
                    AppColors.blue.withValues(alpha: 0.14),
                    AppColors.white.withValues(alpha: 0),
                  ],
                  radius: 0.85,
                ),
              ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 25.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      IconButton(
                        key: const ValueKey('role_back_to_phone'),
                        tooltip: widget.language == 'አማርኛ'
                            ? 'ወደ ስልክ ቁጥር ማስገቢያ'
                            : 'Back to phone number',
                        onPressed: _saving ? null : _backToPhoneEntry,
                        icon: const Icon(
                          Icons.arrow_back_rounded,
                          color: AppColors.black,
                        ),
                      ),
                      Image.asset(
                        'assets/logo.png',
                        width: 42,
                        height: 42,
                        fit: BoxFit.contain,
                      ),
                      const SizedBox(width: 10),
                      RichText(
                        text: const TextSpan(
                          children: [
                            TextSpan(
                              text: 'Pay',
                              style: TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.bold,
                                color: AppColors.blue,
                              ),
                            ),
                            TextSpan(
                              text: 'Birr',
                              style: TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF4CAF50),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 28),
                  Center(
                    child: Text(
                      texts['title']!,
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                        color: AppColors.blue,
                      ),
                    ),
                  ),
                  const SizedBox(height: 32),
                  Expanded(
                    child: SingleChildScrollView(
                      child: Column(
                        children: [
                          _buildRoleCard(
                            title: texts['owner']!,
                            description: texts['owner_desc']!,
                            icon: Icons.storefront,
                            roleValue: 'owner',
                          ),
                          const SizedBox(height: 18),
                          _buildRoleCard(
                            title: texts['employee']!,
                            description: texts['employee_desc']!,
                            icon: Icons.badge_outlined,
                            roleValue: 'employee',
                          ),
                        ],
                      ),
                    ),
                  ),
                  Container(
                    width: double.infinity,
                    height: 55,
                    margin: const EdgeInsets.only(bottom: 20, top: 10),
                    decoration: BoxDecoration(
                      color: AppColors.blue,
                      borderRadius: BorderRadius.circular(12),
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.blue.withValues(alpha: 0.25),
                          blurRadius: 16,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: _onContinuePressed,
                        child: Center(
                          child: Text(
                            texts['continue_btn']!,
                            style: const TextStyle(
                              color: AppColors.white,
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
