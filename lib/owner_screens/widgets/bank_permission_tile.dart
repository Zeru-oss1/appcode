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
        border: Border.all(color: AppColors.greyLight),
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
                      color: AppColors.blue.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      isAmharic ? 'ፕሪሚየም' : 'Premium',
                      style: const TextStyle(
                        color: AppColors.blue,
                        fontWeight: FontWeight.bold,
                        fontSize: 10,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          // Locked → lock icon, Unlocked → switch
          if (_isLocked)
            GestureDetector(
              onTap: onLockedTap,
              child: const Padding(
                padding: EdgeInsets.all(8.0),
                child: Icon(
                  Icons.lock_rounded,
                  color: AppColors.greyMedium,
                  size: 20,
                ),
              ),
            )
          else
            Switch(
              value: isEnabled,
              activeColor: AppColors.blue,
              onChanged: onChanged,
            ),
        ],
      ),
    );
  }
}
