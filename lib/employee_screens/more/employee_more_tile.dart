import 'package:flutter/material.dart';
import '../../core/core/app_colors.dart';

enum EmployeeMoreTileTrailing { chevron, toggle, none, text }

class EmployeeMoreTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final EmployeeMoreTileTrailing trailingType;
  final bool toggleValue;
  final ValueChanged<bool>? onToggleChanged;
  final String? trailingText;
  final VoidCallback? onTap;
  final bool isDanger;

  const EmployeeMoreTile({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.trailingType = EmployeeMoreTileTrailing.chevron,
    this.toggleValue = false,
    this.onToggleChanged,
    this.trailingText,
    this.onTap,
    this.isDanger = false,
  });

  @override
  Widget build(BuildContext context) {
    final Color titleColor = isDanger ? AppColors.error : AppColors.black;
    final Color iconColor = isDanger ? AppColors.error : AppColors.blue;

    return InkWell(
      onTap: trailingType == EmployeeMoreTileTrailing.toggle ? null : onTap,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: iconColor.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: iconColor, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: titleColor,
                    ),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle!,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppColors.greyDark,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            _buildTrailing(),
          ],
        ),
      ),
    );
  }

  Widget _buildTrailing() {
    switch (trailingType) {
      case EmployeeMoreTileTrailing.toggle:
        return Switch(
          value: toggleValue,
          activeThumbColor: AppColors.blue,
          onChanged: onToggleChanged,
        );
      case EmployeeMoreTileTrailing.text:
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              trailingText ?? '',
              style: const TextStyle(fontSize: 13, color: AppColors.greyDark),
            ),
            const SizedBox(width: 4),
            const Icon(
              Icons.chevron_right,
              color: AppColors.greyDark,
              size: 20,
            ),
          ],
        );
      case EmployeeMoreTileTrailing.chevron:
        return const Icon(
          Icons.chevron_right,
          color: AppColors.greyDark,
          size: 20,
        );
      case EmployeeMoreTileTrailing.none:
        return const SizedBox.shrink();
    }
  }
}
