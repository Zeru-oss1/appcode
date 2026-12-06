import 'package:flutter/material.dart';
import '../../../core/core/app_colors.dart';

/// Widget — አንድ ባንክ ስም + switch ያሳያል
/// isPremium ሲሆን premium banks ይበሩ፣ ካልሆነ lock ይሆናሉ
class BankPermissionTile extends StatelessWidget {
  final String bankName; // English key (stored in data)
  final String? amharicName; // Amharic display name (optional)
  final bool isFree;
  final bool isPremium; // ← አዲስ — global premium state
  final bool isEnabled;
  final bool isLoading;
  final ValueChanged<bool> onChanged;
  final VoidCallback? onLockedTap;
  final bool isAmharic;

  const BankPermissionTile({
    super.key,
    required this.bankName,
    this.amharicName,
    required this.isFree,
    required this.isPremium,
    required this.isEnabled,
    this.isLoading = false,
    required this.onChanged,
    required this.isAmharic,
    this.onLockedTap,
  });

  String get _displayName {
    if (isAmharic && amharicName != null) return amharicName!;
    return bankName;
  }

  bool get _isLocked => !isFree && !isPremium;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      decoration: BoxDecoration(
        color: _isLocked ? AppColors.greyBackground : AppColors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: _isLocked
              ? AppColors.greyMedium.withValues(alpha: 0.30)
              : AppColors.greyLight,
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Row(
              children: [
                Flexible(
                  child: Text(
                    _displayName,
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                      color: _isLocked ? AppColors.greyMedium : AppColors.black,
                    ),
                  ),
                ),
                if (!isFree) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.greyMedium.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: AppColors.greyMedium.withValues(alpha: 0.25),
                        width: 1,
                      ),
                    ),
                    child: Text(
                      isAmharic ? 'በክፍያ' : 'Paid',
                      style: TextStyle(
                        color: AppColors.greyDark,
                        fontWeight: FontWeight.bold,
                        fontSize: 10,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          // ✨ Toggle with lock icon for premium banks, or loading spinner while saving
          SizedBox(
            width: 52,
            height: 32,
            child: (isLoading && !_isLocked)
                ? const Center(
                    child: SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppColors.blue,
                      ),
                    ),
                  )
                : Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Switch(
                        value: _isLocked ? false : isEnabled,
                        activeColor: AppColors.blue,
                        inactiveThumbColor: _isLocked
                            ? AppColors.greyMedium
                            : AppColors.greyLight,
                        inactiveTrackColor: _isLocked
                            ? AppColors.greyLight
                            : AppColors.greyLight.withValues(alpha: 0.50),
                        onChanged: _isLocked
                            ? (_) {
                                // When locked, tapping toggle opens premium bottom sheet
                                if (onLockedTap != null) onLockedTap!();
                              }
                            : onChanged,
                      ),
                      // Lock icon overlay for premium banks - centered on thumb
                      if (_isLocked)
                        Positioned.fill(
                          child: Align(
                            alignment: Alignment.center,
                            child: IgnorePointer(
                              child: Icon(
                                Icons.lock_rounded,
                                size: 14,
                                color: AppColors.greyDark,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}
