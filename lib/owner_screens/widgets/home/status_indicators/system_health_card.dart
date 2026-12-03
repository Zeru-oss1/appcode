import 'package:flutter/material.dart';
import '../../../../core/core/app_colors.dart';

/// System health banner — shows ONLY when notification access or the phone's
/// battery saver is a problem. Each issue has its own "Fix" button.
/// null = not checked yet (nothing is shown, so no false alarm on opening).
class SystemStatusBanner extends StatelessWidget {
  final bool? notificationEnabled;
  final bool? backgroundRunning; // battery saver may NOT stop the app
  final bool isAmharic;
  final VoidCallback onFixNotification;
  final VoidCallback onFixBackground;

  /// PR 2: owner SIM-lock permission missing → capture and sharing are stopped.
  final bool simPermissionNeeded;
  final VoidCallback? onFixSimPermission;

  const SystemStatusBanner({
    super.key,
    required this.notificationEnabled,
    required this.backgroundRunning,
    required this.isAmharic,
    required this.onFixNotification,
    required this.onFixBackground,
    this.simPermissionNeeded = false,
    this.onFixSimPermission,
  });

  bool get _showSim => simPermissionNeeded && onFixSimPermission != null;

  bool get _hasIssue =>
      notificationEnabled == false || backgroundRunning == false || _showSim;

  @override
  Widget build(BuildContext context) {
    return AnimatedSize(
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeInOut,
      child: _hasIssue
          ? _HealthCard(
              showSimPermission: _showSim,
              showNotification: notificationEnabled == false,
              showBackground: backgroundRunning == false,
              isAmharic: isAmharic,
              onFixSimPermission: onFixSimPermission,
              onFixNotification: onFixNotification,
              onFixBackground: onFixBackground,
            )
          : const SizedBox.shrink(),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
class _HealthCard extends StatefulWidget {
  final bool showSimPermission;
  final bool showNotification;
  final bool showBackground;
  final bool isAmharic;
  final VoidCallback? onFixSimPermission;
  final VoidCallback onFixNotification;
  final VoidCallback onFixBackground;

  const _HealthCard({
    this.showSimPermission = false,
    this.onFixSimPermission,
    required this.showNotification,
    required this.showBackground,
    required this.isAmharic,
    required this.onFixNotification,
    required this.onFixBackground,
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
              color: AppColors.greyLight,
              width: 1.0,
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
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.showSimPermission && widget.onFixSimPermission != null)
                _IssueRow(
                  icon: Icons.sim_card_alert_rounded,
                  iconColor: AppColors.error,
                  iconBg: AppColors.greyBackground,
                  label: widget.isAmharic
                      ? 'የሲም ፍቃድ የለም — ክፍያ ማንበብና ለሰራተኛው ማጋራት ቆሟል'
                      : 'SIM permission missing — payment reading and sharing are stopped',
                  buttonLabel: widget.isAmharic
                      ? 'ክፍያዎችን ለመለየት እና ለሰራተኛው ለማረጋገጥ ፍቃድ ስጥ'
                      : 'Allow to detect payments and confirm them to your employee',
                  onFix: widget.onFixSimPermission!,
                  showDivider: widget.showNotification || widget.showBackground,
                ),
              if (widget.showNotification)
                _IssueRow(
                  icon: Icons.notifications_off_rounded,
                  iconColor: AppColors.greyDark,
                  iconBg: AppColors.greyBackground,
                  label: widget.isAmharic
                      ? 'Notification ጠፍቷል — PayBirr ክፍያ ሲደርስ ላያሳውቅ ይችላል'
                      : 'Notifications off — PayBirr may miss incoming payments',
                  buttonLabel: widget.isAmharic ? 'አስተካክል' : 'Fix',
                  onFix: widget.onFixNotification,
                  showDivider: widget.showNotification && widget.showBackground,
                ),
              if (widget.showBackground)
                _IssueRow(
                  icon: Icons.pause_circle_outline_rounded,
                  iconColor: AppColors.greyDark,
                  iconBg: AppColors.greyBackground,
                  label: widget.isAmharic
                      ? 'ባትሪ ቆጣቢ PayBirrን ሊያቆም ይችላል — ክፍያ ሊያመልጥ ይችላል'
                      : 'Battery saver may stop PayBirr — payments may be missed',
                  buttonLabel: widget.isAmharic ? 'አስተካክል' : 'Fix',
                  onFix: widget.onFixBackground,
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
            // Fix button (long labels wrap instead of squeezing the issue text)
            GestureDetector(
              onTap: onFix,
              child: Container(
                constraints: const BoxConstraints(maxWidth: 150),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: AppColors.blue,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.blue.withValues(alpha: 0.18),
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Text(
                  buttonLabel,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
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
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 10),
            child: Divider(
              height: 1,
              color: AppColors.greyLight,
            ),
          ),
      ],
    );
  }
}
