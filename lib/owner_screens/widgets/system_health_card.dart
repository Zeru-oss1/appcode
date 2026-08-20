import 'package:flutter/material.dart';
import '../../core/core/app_colors.dart';

class SystemHealthCard extends StatelessWidget {
  final bool isAmharic;
  final bool notificationListenerOk;
  final bool internetOk;
  final bool backgroundServiceOk;
  final VoidCallback onFix;

  const SystemHealthCard({
    super.key,
    required this.isAmharic,
    required this.notificationListenerOk,
    required this.internetOk,
    required this.backgroundServiceOk,
    required this.onFix,
  });

  Widget _statusRow(String label, bool ok) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Icon(
            ok ? Icons.check_circle_rounded : Icons.error_outline_rounded,
            color: ok ? AppColors.black : AppColors.greyDark,
            size: 18,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: AppColors.black,
              ),
            ),
          ),
          if (!ok)
            Text(
              isAmharic ? 'ችግር አለ' : 'Issue',
              style: const TextStyle(
                fontSize: 11.5,
                color: AppColors.greyDark,
                fontWeight: FontWeight.w600,
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    bool allOk = notificationListenerOk && internetOk && backgroundServiceOk;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: AppColors.greyLight,
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.black.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                allOk
                    ? Icons.verified_user_outlined
                    : Icons.info_outline_rounded,
                color: AppColors.black,
                size: 20,
              ),
              const SizedBox(width: 8),
              Text(
                isAmharic ? 'የስርዓት ሁኔታ' : 'System Health',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 14.5,
                  color: AppColors.black,
                ),
              ),
            ],
          ),
          const Divider(height: 20, color: AppColors.greyLight),
          _statusRow(
            isAmharic ? 'የማሳወቂያ አድማጭ' : 'Notification Listener',
            notificationListenerOk,
          ),
          _statusRow(
            isAmharic ? 'የኢንተርኔት ግንኙነት' : 'Internet Connection',
            internetOk,
          ),
          _statusRow(
            isAmharic ? 'የጀርባ አገልግሎት' : 'Background Service',
            backgroundServiceOk,
          ),
          if (!allOk) ...[
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              height: 42,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: AppColors.blue,
                  borderRadius: BorderRadius.circular(10),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.blue.withValues(alpha: 0.18),
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: onFix,
                    child: Center(
                      child: Text(
                        isAmharic ? 'አስተካክል' : 'Fix Now',
                        style: const TextStyle(
                          color: AppColors.white,
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
