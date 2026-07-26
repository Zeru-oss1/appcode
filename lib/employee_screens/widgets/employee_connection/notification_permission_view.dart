import 'package:flutter/material.dart';

class NotificationPermissionView extends StatelessWidget {
  final bool isAmharic;
  final VoidCallback onContinue;

  const NotificationPermissionView({
    super.key,
    required this.isAmharic,
    required this.onContinue,
  });

  static const Color primaryColor = Color(0xFF1565C0);
  static const Color successColor = Color(0xFF16A34A); // አረንጓዴ ቀለም
  static const Color surfaceColor = Color(0xFFF8F9FA);
  static const Color primaryText = Color(0xFF111827);
  static const Color secondaryText = Color(0xFF6B7280);
  static const Color borderColor = Color(0xFFE5E7EB);

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: double.infinity,
              // ካርዱ ሰፋ እንዲል vertical padding ጨምረናል (32)
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 32),
              decoration: BoxDecoration(
                color: surfaceColor,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: borderColor),
              ),
              child: Column(
                children: [
                  // 2. ደውሉ (በምስሉ ላይ እንዳለው)
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: primaryColor.withValues(alpha: 0.1),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.notifications_active_rounded,
                      color: primaryColor,
                      size: 32,
                    ),
                  ),
                  const SizedBox(height: 20),

                  // 3. ዋናው ማብራሪያ
                  Text(
                    isAmharic
                        ? '🔔 ከአሁን ጀምሮ የደንበኞችን የሞባይል ክፍያ በዚህ አፕ ማወቅ ይችላሉ። ደንበኞች ክፍያ ሲፈፅሙ ፈጣን ማረጋገጫ ይደርስዎታል።'
                        : '🔔 you can track customer mobile payments using this app. You will receive instant confirmation when customers make payments.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 15,
                      color: primaryText,
                      height: 1.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 12),

                  // 4. የማጠቃለያ ማብራሪያ (የማይፈለጉት ፅሁፎች ጠፍተዋል)
                  Text(
                    isAmharic
                        ? 'ቀጥል ብለው ፍቃድ በመስጠት ወደ ስራዎ መግባት ይችላሉ'
                        : 'Grant permission by pressing continue to start your work.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 13,
                      color: secondaryText,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 28),

            // 5. አዝራር
            SizedBox(
              width: double.infinity,
              height: 52,
              child: ElevatedButton(
                onPressed: onContinue,
                style: ElevatedButton.styleFrom(
                  backgroundColor: primaryColor,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                child: Text(
                  isAmharic ? 'ቀጥል' : 'Continue',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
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
