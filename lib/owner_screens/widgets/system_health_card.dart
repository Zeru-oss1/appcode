import 'package:flutter/material.dart';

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
            ok ? Icons.check_circle : Icons.error_outline,
            color: ok ? const Color(0xFF16A34A) : const Color(0xFFF59E0B),
            size: 18,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          if (!ok)
            Text(
              isAmharic ? 'ችግር አለ' : 'Issue',
              style: const TextStyle(
                fontSize: 11.5,
                color: Color(0xFFF59E0B),
                fontWeight: FontWeight.bold,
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
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 12,
            offset: const Offset(0, 4),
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
                    : Icons.warning_amber_rounded,
                color: allOk
                    ? const Color(0xFF16A34A)
                    : const Color(0xFFF59E0B),
                size: 20,
              ),
              const SizedBox(width: 8),
              Text(
                isAmharic ? 'የስርዓት ሁኔታ' : 'System Health',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 14.5,
                ),
              ),
            ],
          ),
          const Divider(height: 20),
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
                  gradient: const LinearGradient(
                    colors: [Color(0xFF0052CC), Color(0xFF009B8C)],
                  ),
                  borderRadius: BorderRadius.circular(10),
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
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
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
