import 'package:flutter/material.dart';
import '../../../../core/core/app_colors.dart';

/// Compact internet status pill that lives inside the app-bar header row.
///
/// States:
///   [status] == null  → checking (spinner)
///   [status] == true  → connected (green, auto-hides via [showConnected])
///   [status] == false → no internet (red, stays until reconnected)
class InternetStatusPill extends StatelessWidget {
  final bool? status;        // null=checking, true=connected, false=offline
  final bool showConnected;  // whether to show the "connected" pill
  final Animation<double> connectedAnimation;
  final bool isAmharic;

  const InternetStatusPill({
    super.key,
    required this.status,
    required this.showConnected,
    required this.connectedAnimation,
    required this.isAmharic,
  });

  @override
  Widget build(BuildContext context) {
    // Connected and banner already dismissed → show nothing
    if (status == true && !showConnected) return const SizedBox.shrink();

    if (status == null) {
      // ── Checking ─────────────────────────────────────────────────────────
      return _Pill(
        backgroundColor: AppColors.white.withValues(alpha: 0.18),
        borderColor: AppColors.white.withValues(alpha: 0.28),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 9,
              height: 9,
              child: CircularProgressIndicator(
                strokeWidth: 1.5,
                valueColor: AlwaysStoppedAnimation<Color>(
                  AppColors.white.withValues(alpha: 0.9),
                ),
              ),
            ),
            const SizedBox(width: 5),
            Text(
              isAmharic ? 'በመገናኘት ላይ' : 'Connecting',
              style: TextStyle(
                fontSize: 10,
                color: AppColors.white.withValues(alpha: 0.92),
                fontWeight: FontWeight.w600,
                letterSpacing: 0.1,
              ),
            ),
          ],
        ),
      );
    }

    if (status == true && showConnected) {
      // ── Connected (briefly shown, then fades out) ─────────────────────────
      return FadeTransition(
        opacity: connectedAnimation,
        child: _Pill(
          backgroundColor: AppColors.success.withValues(alpha: 0.28),
          borderColor: AppColors.success.withValues(alpha: 0.55),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.wifi_rounded, size: 10, color: AppColors.white),
              const SizedBox(width: 4),
              Text(
                isAmharic ? 'ተገናኝቷል' : 'Connected',
                style: const TextStyle(
                  fontSize: 10,
                  color: AppColors.white,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.1,
                ),
              ),
            ],
          ),
        ),
      );
    }

    // ── Offline ──────────────────────────────────────────────────────────────
    return _Pill(
      backgroundColor: AppColors.error.withValues(alpha: 0.30),
      borderColor: AppColors.error.withValues(alpha: 0.65),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.wifi_off_rounded, size: 10, color: AppColors.white),
          const SizedBox(width: 4),
          Text(
            isAmharic ? 'ኢንተርኔት የለም' : 'No Internet',
            style: const TextStyle(
              fontSize: 10,
              color: AppColors.white,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.1,
            ),
          ),
        ],
      ),
    );
  }
}

// ── Internal helper ───────────────────────────────────────────────────────────
class _Pill extends StatelessWidget {
  final Color backgroundColor;
  final Color borderColor;
  final Widget child;

  const _Pill({
    required this.backgroundColor,
    required this.borderColor,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: borderColor, width: 1),
      ),
      child: child,
    );
  }
}
