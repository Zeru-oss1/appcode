import 'package:flutter/material.dart';
import '../../../core/core/app_colors.dart';

/// Mock state - Firebase/Background Service ከገቡ በኋላ እውነተኛ data ይተካዋል
class SystemStatusBanner extends StatelessWidget {
  final bool notificationEnabled;
  final bool internetConnected;
  final bool backgroundRunning;
  final bool isAmharic;
  final VoidCallback onFixPressed;

  const SystemStatusBanner({
    super.key,
    required this.notificationEnabled,
    required this.internetConnected,
    required this.backgroundRunning,
    required this.isAmharic,
    required this.onFixPressed,
  });

  bool get _hasIssue =>
      !notificationEnabled || !internetConnected || !backgroundRunning;

  @override
  Widget build(BuildContext context) {
    return AnimatedSize(
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeInOut,
      child: _hasIssue
          ? _WarningCard(
              notificationEnabled: notificationEnabled,
              internetConnected: internetConnected,
              backgroundRunning: backgroundRunning,
              isAmharic: isAmharic,
              onFixPressed: onFixPressed,
            )
          : const SizedBox.shrink(),
    );
  }
}

class _WarningCard extends StatefulWidget {
  final bool notificationEnabled;
  final bool internetConnected;
  final bool backgroundRunning;
  final bool isAmharic;
  final VoidCallback onFixPressed;

  const _WarningCard({
    required this.notificationEnabled,
    required this.internetConnected,
    required this.backgroundRunning,
    required this.isAmharic,
    required this.onFixPressed,
  });

  @override
  State<_WarningCard> createState() => _WarningCardState();
}

class _WarningCardState extends State<_WarningCard>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _fade;
  late Animation<Offset> _slide;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 250),
    )..forward();
    _fade = CurvedAnimation(parent: _ctrl, curve: Curves.easeIn);
    _slide = Tween<Offset>(
      begin: const Offset(0, -0.3),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOut));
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
          padding: const EdgeInsets.all(14),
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
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.info_outline_rounded,
                    color: AppColors.greyDark,
                    size: 18,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    widget.isAmharic ? 'ትኩረት ያስፈልጋል' : 'Attention Required',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: AppColors.black,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (!widget.notificationEnabled)
                _IssueRow(
                  label: widget.isAmharic
                      ? 'Notification ጠፍቷል'
                      : 'Notification disabled',
                  buttonLabel: widget.isAmharic ? 'አስተካክል' : 'Fix',
                  onTap: widget.onFixPressed,
                ),
              if (!widget.backgroundRunning)
                _IssueRow(
                  label: widget.isAmharic
                      ? 'Background Service ቆሟል'
                      : 'Background Service stopped',
                  buttonLabel: widget.isAmharic ? 'አስተካክል' : 'Fix',
                  onTap: widget.onFixPressed,
                ),
              if (!widget.internetConnected)
                _IssueRow(
                  label: widget.isAmharic ? 'Internet የለም' : 'No internet',
                  buttonLabel: widget.isAmharic ? 'ደግመህ ሞክር' : 'Retry',
                  onTap: widget.onFixPressed,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _IssueRow extends StatelessWidget {
  final String label;
  final String buttonLabel;
  final VoidCallback onTap;

  const _IssueRow({
    required this.label,
    required this.buttonLabel,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          const Icon(Icons.error_outline_rounded, size: 15, color: AppColors.greyDark),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: AppColors.black,
              ),
            ),
          ),
          GestureDetector(
            onTap: onTap,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              decoration: BoxDecoration(
                color: AppColors.blue,
                borderRadius: BorderRadius.circular(16),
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
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.white,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
