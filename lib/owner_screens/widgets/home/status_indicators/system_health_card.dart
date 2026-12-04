import 'package:flutter/material.dart';
import '../../../../core/core/app_colors.dart';

/// System health banner — shows ONLY when notification access, the phone's
/// battery saver or (PR 2) the SIM-lock permission is a problem. Each issue
/// has its own "Fix" button.
/// null = not checked yet (nothing is shown, so no false alarm on opening).
class SystemStatusBanner extends StatelessWidget {
  final bool? notificationEnabled;
  final bool? backgroundRunning; // battery saver may NOT stop the app
  final bool isAmharic;
  final VoidCallback onFixNotification;
  final VoidCallback onFixBackground;

  /// PR 2: false = READ_PHONE_STATE missing or SIMs not registered, so
  /// payment reading and sharing are stopped.
  final bool? simLockReady;
  final VoidCallback? onFixSimLock;

  /// true = the permission itself is missing; false = permission is there but
  /// this phone's SIM is not registered yet (e.g. no readable SIM).
  final bool simPermissionMissing;

  const SystemStatusBanner({
    super.key,
    required this.notificationEnabled,
    required this.backgroundRunning,
    required this.isAmharic,
    required this.onFixNotification,
    required this.onFixBackground,
    this.simLockReady,
    this.onFixSimLock,
    this.simPermissionMissing = true,
  });

  bool get _showSim => simLockReady == false && onFixSimLock != null;

  bool get _hasIssue =>
      notificationEnabled == false || backgroundRunning == false || _showSim;

  @override
  Widget build(BuildContext context) {
    return AnimatedSize(
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeInOut,
      child: _hasIssue
          ? _HealthCard(
              showNotification: notificationEnabled == false,
              showBackground: backgroundRunning == false,
              showSim: _showSim,
              simPermissionMissing: simPermissionMissing,
              isAmharic: isAmharic,
              onFixNotification: onFixNotification,
              onFixBackground: onFixBackground,
              onFixSim: onFixSimLock ?? () {},
            )
          : const SizedBox.shrink(),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
class _HealthCard extends StatefulWidget {
  final bool showNotification;
  final bool showBackground;
  final bool showSim;
  final bool simPermissionMissing;
  final bool isAmharic;
  final VoidCallback onFixNotification;
  final VoidCallback onFixBackground;
  final VoidCallback onFixSim;

  const _HealthCard({
    required this.showNotification,
    required this.showBackground,
    required this.showSim,
    required this.simPermissionMissing,
    required this.isAmharic,
    required this.onFixNotification,
    required this.onFixBackground,
    required this.onFixSim,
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
              if (widget.showSim)
                _IssueRow(
                  icon: Icons.sim_card_alert_rounded,
                  iconColor: AppColors.error,
                  iconBg: AppColors.greyBackground,
                  label: widget.simPermissionMissing
                      ? (widget.isAmharic
                            ? 'የሲም ፍቃድ ስለሌለ ክፍያ ማንበብና ለሰራተኛው ማጋራት ቆሟል'
                            : 'No SIM permission — payment reading and sharing are stopped')
                      : (widget.isAmharic
                            ? 'የዚህ ስልክ ሲም ገና አልተመዘገበም (ሲም አልተገኘም) — ክፍያ ማንበብና ማጋራት ቆሟል'
                            : 'This phone\'s SIM is not registered yet (no SIM found) — payment reading and sharing are stopped'),
                  buttonLabel: widget.simPermissionMissing
                      ? (widget.isAmharic
                            ? 'ክፍያዎችን ለመለየት እና ለሰራተኛው ለማረጋገጥ ፍቃድ ስጥ'
                            : 'Allow to detect payments and confirm them to your employee')
                      : (widget.isAmharic ? 'ሲሙን መዝግብ' : 'Register SIM'),
                  onFix: widget.onFixSim,
                  showDivider: widget.showNotification || widget.showBackground,
                  buttonBelow: true,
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

  /// PR 2: a long button label goes on its own full-width line.
  final bool buttonBelow;

  const _IssueRow({
    required this.icon,
    required this.iconColor,
    required this.iconBg,
    required this.label,
    required this.buttonLabel,
    required this.onFix,
    required this.showDivider,
    this.buttonBelow = false,
  });

  Widget _button() {
    return GestureDetector(
      onTap: onFix,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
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
    );
  }

  @override
  Widget build(BuildContext context) {
    if (buttonBelow) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: iconBg,
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 18, color: iconColor),
              ),
              const SizedBox(width: 10),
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
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(width: double.infinity, child: _button()),
          if (showDivider)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 10),
              child: Divider(height: 1, color: AppColors.greyLight),
            ),
        ],
      );
    }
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
