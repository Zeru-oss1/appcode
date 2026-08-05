import 'package:flutter/material.dart';
import '../../../../core/core/app_colors.dart';
import '../../widgets/employees/employee_list_card.dart';

class EmployeeStatusSection extends StatelessWidget {
  final bool isAmharic;
  final List<Map<String, dynamic>> employees;
  final VoidCallback? onViewAll;
  final VoidCallback? onAddEmployee;

  const EmployeeStatusSection({
    super.key,
    required this.isAmharic,
    required this.employees,
    this.onViewAll,
    this.onAddEmployee,
  });

  @override
  Widget build(BuildContext context) {
    // employees already carry isPending/isOnline/isPaused directly
    // (same shape as manage_employees_page — no adaptation needed)
    final adapted = employees.toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ── section header ──────────────────────────────────────────────────
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.people_alt_rounded,
                  size: 17,
                  color: AppColors.blue,
                ),
                const SizedBox(width: 7),
                Text(
                  isAmharic ? 'የሰራተኞች ሁኔታ' : 'Employee Status',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: AppColors.black,
                  ),
                ),
              ],
            ),
            GestureDetector(
              onTap: onViewAll,
              child: Text(
                isAmharic ? 'ሁሉንም →' : 'View all →',
                style: const TextStyle(
                  color: AppColors.blue,
                  fontWeight: FontWeight.bold,
                  fontSize: 12.5,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),

        // ── list or empty state ─────────────────────────────────────────────
        if (adapted.isEmpty)
          _emptyState(context)
        else
          ...List.generate(adapted.length, (i) {
            return EmployeeListCard(
              isAmharic: isAmharic,
              employee: adapted[i],
              index: i + 1,
              showActions: false, // ← home ላይ buttons አይታዩ
              onManage: () => onViewAll?.call(),
              onCancelOrRemove: () => onViewAll?.call(),
            );
          }),
      ],
    );
  }

  Widget _emptyState(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.greyLight),
      ),
      child: Column(
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: AppColors.blue.withValues(alpha: 0.07),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.people_outline_rounded,
              size: 26,
              color: AppColors.blue,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            isAmharic ? 'ምንም ሰራተኛ የለም' : 'No employees yet',
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: AppColors.black,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            isAmharic
                ? 'ሰራተኛ ጨምረው ክፍያ ለማጋራት ያስችሉዎታል'
                : 'Add employees to share payment messages',
            style: const TextStyle(fontSize: 12, color: AppColors.greyDark),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 14),
          GestureDetector(
            onTap: onAddEmployee ?? onViewAll,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.blue,
                borderRadius: BorderRadius.circular(12),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.blue.withValues(alpha: 0.25),
                    blurRadius: 8,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.person_add_rounded,
                    size: 16,
                    color: AppColors.white,
                  ),
                  const SizedBox(width: 7),
                  Text(
                    isAmharic ? 'ሰራተኛ ይመዝግቡ' : 'Add Employee',
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.bold,
                      color: AppColors.white,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
