import 'package:flutter/material.dart';
import '../../../../core/core/app_colors.dart';

/// System health banner — shows ONLY when notification or background service
/// has an issue. Each issue has its own "Fix" button.
/// Internet connectivity is handled separately by [InternetStatusPill].
class SystemStatusBanner extends StatelessWidget {
  final bool notificationEnabled;
  final bool backgroundRunning;
  final bool isAmharic;
  final VoidCallback onFixPressed;

  const SystemStatusBanner({
    super.key,
    required this.notificationEnabled,
    required this.backgroundRunning,
    required this.isAmharic,
    required this.onFixPressed,
  });

  bool get _hasIssue => !notificationEnabled || !backgroundRunning;

  @override
  Widget build(BuildContext context) {
    return AnimatedSize(
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeInOut,
      child: _hasIssue
          ? _HealthCard(
              notificationEnabled: notificationEnabled,
              backgroundRunning: backgroundRunning,
              isAmharic: isAmharic,
              onFixPressed: onFixPressed,
            )
          : const SizedBox.shrink(),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
class _HealthCard extends StatefulWidget {
  final bool notificationEnabled;
  final bool backgroundRunning;
  final bool isAmharic;
  final VoidCallback onFixPressed;

  const _HealthCard({
    required this.notificationEnabled,
    required this.backgroundRunning,
    required this.isAmharic,
    required this.onFixPressed,
  });

  @override
  State<_HealthCard> createState() => _HealthCardState();
}

class _HealthCardState extends State<_HealthCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _fade;
  late final Animation<Offset> _slide;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 320),
    )..forward();
    _fade = CurvedAnimation(parent: _ctrl, curve: Curves.easeIn);
    _slide = Tween<Offset>(
      begin: const Offset(0, -0.2),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOutCubic));
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _fade,
      child: SlideTransition(
        position: _slide,
        child: Container(
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 0),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: AppColors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: const Color(0xFFFFA726).withValues(alpha: 0.50),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFFFFA726).withValues(alpha: 0.14),
                blurRadius: 14,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!widget.notificationEnabled)
                _IssueRow(
                  icon: Icons.notifications_off_rounded,
                  iconColor: const Color(0xFFF57C00),
                  iconBg: const Color(0xFFFFF3E0),
                  label: widget.isAmharic
                      ? 'Notification ጠፍቷል — PayBirr ክፍያ ሲደርስ ላያሳውቅ ይችላል'
                      : 'Notifications off — PayBirr may miss incoming payments',
                  buttonLabel: widget.isAmharic ? 'አስተካክል' : 'Fix',
                  onFix: widget.onFixPressed,
                  showDivider:
                      !widget.notificationEnabled && !widget.backgroundRunning,
                ),
              if (!widget.backgroundRunning)
                _IssueRow(
                  icon: Icons.pause_circle_outline_rounded,
                  iconColor: const Color(0xFFD32F2F),
                  iconBg: const Color(0xFFFFEBEE),
                  label: widget.isAmharic
                      ? 'Background Service ቆሟል — ክፍያ ማስተላለፍ ሊቋረጥ ይችላል'
                      : 'Background service stopped — payment forwarding may fail',
                  buttonLabel: widget.isAmharic ? 'አስተካክል' : 'Fix',
                  onFix: widget.onFixPressed,
                  showDivider: false,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Single issue row ──────────────────────────────────────────────────────────
class _IssueRow extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final Color iconBg;
  final String label;
  final String buttonLabel;
  final VoidCallback onFix;
  final bool showDivider;

  const _IssueRow({
    required this.icon,
    required this.iconColor,
    required this.iconBg,
    required this.label,
    required this.buttonLabel,
    required this.onFix,
    required this.showDivider,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // Icon circle
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(color: iconBg, shape: BoxShape.circle),
              child: Icon(icon, size: 18, color: iconColor),
            ),
            const SizedBox(width: 10),
            // Label
            Expanded(
              child: Text(
                label,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                  color: AppColors.black,
                  height: 1.4,
                ),
              ),
            ),
            const SizedBox(width: 10),
            // Fix button
            GestureDetector(
              onTap: onFix,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: iconColor,
                  borderRadius: BorderRadius.circular(22),
                  boxShadow: [
                    BoxShadow(
                      color: iconColor.withValues(alpha: 0.30),
                      blurRadius: 8,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: Text(
                  buttonLabel,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: AppColors.white,
                    letterSpacing: 0.2,
                  ),
                ),
              ),
            ),
          ],
        ),
        // Divider between two issues
        if (showDivider)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Divider(
              height: 1,
              color: const Color(0xFFFFA726).withValues(alpha: 0.25),
            ),
          ),
      ],
    );
  }
}
