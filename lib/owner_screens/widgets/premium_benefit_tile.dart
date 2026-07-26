import 'package:flutter/material.dart';

class PaymentPremiumPage extends StatelessWidget {
  final bool isAmharic;

  const PaymentPremiumPage({super.key, required this.isAmharic});

  // Business Professional Colors (Design Tokens)
  static const Color primaryBlue = Color(0xFF0052CC);
  static const Color secondaryTeal = Color(0xFF009B8C);
  static const Color businessDark = Color(0xFF1E293B);
  static const Color textGrey = Color(0xFF64748B);
  static const Color pageBg = Color(0xFFF8FAFC);

  // Universal Blue Gradient for Buttons and Active elements
  static const LinearGradient actionGradient = LinearGradient(
    colors: [primaryBlue, secondaryTeal],
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: pageBg,
      body: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 20.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildTopHeader(),
              const SizedBox(height: 24),
              _buildCurrentPlanCard(),
              const SizedBox(height: 28),

              Text(
                isAmharic ? 'Premium ሲያገኙ' : 'Premium Benefits',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: businessDark,
                ),
              ),
              const SizedBox(height: 16),

              // Premium Benefits List
              PremiumBenefitTile(
                icon: Icons.people_alt_rounded,
                title: isAmharic ? 'ተጨማሪ ሰራተኞች' : 'More Employees',
                description: isAmharic
                    ? 'ከ2 በላይ ሰራተኞችን ያስተዳድሩ'
                    : 'Manage more than 2 employees',
                isAvailableNow: false,
                isAmharic: isAmharic,
              ),
              PremiumBenefitTile(
                icon: Icons.analytics_rounded,
                title: isAmharic ? 'የላቀ ሪፖርት' : 'Advanced Analytics',
                description: isAmharic
                    ? 'የንግድዎን እንቅስቃሴ በቀላሉ ይከታተሉ'
                    : 'Track your business performance easily',
                isAvailableNow: false,
                isAmharic: isAmharic,
              ),
              PremiumBenefitTile(
                icon: Icons.admin_panel_settings_rounded,
                title: isAmharic
                    ? 'የተጨማሪ ደህንነት ቁጥጥር'
                    : 'Advanced Security Control',
                description: isAmharic
                    ? 'የሰራተኞች ፍቃድ በተሻለ መንገድ ያስተዳድሩ'
                    : 'Manage employee permissions securely',
                isAvailableNow: false,
                isAmharic: isAmharic,
              ),

              const SizedBox(height: 32),
              _buildUpgradeCTA(context),
              const SizedBox(height: 40),
            ],
          ),
        ),
      ),
    );
  }

  // ===========================================================================
  // 1. TOP HEADER SECTION
  // ===========================================================================
  Widget _buildTopHeader() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: primaryBlue.withValues(alpha: 0.04),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
        border: Border.all(color: Colors.grey.shade100),
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: primaryBlue.withValues(alpha: 0.08),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.trending_up_rounded, // Business growth icon
              color: primaryBlue,
              size: 36,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            isAmharic ? 'የተሻለ የንግድ አስተዳደር' : 'Better Business Management',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: businessDark,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            isAmharic
                ? 'ተጨማሪ ባህሪያትን በመጠቀም ንግድዎን በቀላሉ ያስተዳድሩ'
                : 'Manage your business easily with additional features',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 14, color: textGrey, height: 1.4),
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // 2. CURRENT PLAN CARD
  // ===========================================================================
  Widget _buildCurrentPlanCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Free Plan',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: Colors.grey.shade800,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: Colors.grey.shade100,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  isAmharic ? 'የአሁኑ' : 'Current',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: Colors.grey.shade600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          _buildCheckItem(isAmharic ? '2 ሰራተኞች' : '2 Employees'),
          const SizedBox(height: 8),
          _buildCheckItem(
            isAmharic ? 'Basic notifications' : 'Basic notifications',
          ),
          const SizedBox(height: 8),
          _buildCheckItem(isAmharic ? 'Basic management' : 'Basic management'),
        ],
      ),
    );
  }

  Widget _buildCheckItem(String text) {
    return Row(
      children: [
        const Icon(
          Icons.check_circle_outline_rounded,
          color: secondaryTeal,
          size: 20,
        ),
        const SizedBox(width: 10),
        Text(
          text,
          style: const TextStyle(
            fontSize: 14,
            color: businessDark,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }

  // ===========================================================================
  // 3. UPGRADE CTA SECTION
  // ===========================================================================
  Widget _buildUpgradeCTA(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: primaryBlue.withValues(alpha: 0.1)),
        boxShadow: [
          BoxShadow(
            color: primaryBlue.withValues(alpha: 0.05),
            blurRadius: 20,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        children: [
          Text(
            isAmharic
                ? 'የንግድዎን አስተዳደር ያሳድጉ'
                : 'Upgrade Your Business Management',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: businessDark,
            ),
          ),
          const SizedBox(height: 16),
          InkWell(
            onTap: () {
              // Action logic goes here
            },
            borderRadius: BorderRadius.circular(14),
            child: Ink(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 16),
              decoration: BoxDecoration(
                gradient: actionGradient, // Blue Gradient Required
                borderRadius: BorderRadius.circular(14),
              ),
              child: Center(
                child: Text(
                  isAmharic ? 'Premium ይጀምሩ' : 'Start Premium',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.3,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ===========================================================================
// PREMIUM BENEFIT TILE COMPONENT
// ===========================================================================
class PremiumBenefitTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String description; // አዲስ የተጨመረ - አጭር ማብራሪያ ለመያዝ
  final bool isAvailableNow;
  final bool isAmharic;

  const PremiumBenefitTile({
    super.key,
    required this.icon,
    required this.title,
    required this.description,
    required this.isAvailableNow,
    required this.isAmharic,
  });

  @override
  Widget build(BuildContext context) {
    const Color businessDark = Color(0xFF1E293B);
    const Color textGrey = Color(0xFF64748B);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade100),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. Icon Container
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isAvailableNow
                  ? PaymentPremiumPage.primaryBlue.withValues(alpha: 0.1)
                  : Colors.grey.shade100,
            ),
            child: Icon(
              isAvailableNow ? icon : Icons.lock_outline_rounded,
              color: isAvailableNow
                  ? PaymentPremiumPage.primaryBlue
                  : Colors.grey.shade400,
              size: 22,
            ),
          ),
          const SizedBox(width: 16),

          // 2. Texts (Title & Description)
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                    color: businessDark,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  description,
                  style: const TextStyle(
                    fontSize: 13,
                    color: textGrey,
                    height: 1.3,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),

          // 3. Status Badge
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: isAvailableNow
                  ? PaymentPremiumPage.primaryBlue.withValues(alpha: 0.1)
                  : Colors.grey.shade100,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              isAvailableNow
                  ? (isAmharic ? 'ንቁ' : 'Active')
                  : (isAmharic ? 'በቅርቡ' : 'Soon'),
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: isAvailableNow
                    ? PaymentPremiumPage.primaryBlue
                    : Colors.grey.shade500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
