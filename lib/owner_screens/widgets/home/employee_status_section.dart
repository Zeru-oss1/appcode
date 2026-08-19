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
      padding: const EdgeInsets.all(32),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.white, AppColors.blue.withValues(alpha: 0.02)],
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: AppColors.blue.withValues(alpha: 0.1),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.blue.withValues(alpha: 0.05),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          // ✅ Animated icon container
          TweenAnimationBuilder<double>(
            duration: const Duration(milliseconds: 800),
            tween: Tween(begin: 0.0, end: 1.0),
            builder: (context, value, child) {
              return Transform.scale(
                scale: 0.8 + (0.2 * value),
                child: Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        AppColors.blue.withValues(alpha: 0.15),
                        AppColors.blue.withValues(alpha: 0.08),
                      ],
                    ),
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.blue.withValues(alpha: 0.2),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: const Icon(
                    Icons.people_outline_rounded,
                    size: 32,
                    color: AppColors.blue,
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 16),
          Text(
            isAmharic ? 'ምንም ሰራተኛ የለም' : 'No employees yet',
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: AppColors.black,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            isAmharic
                ? 'ሰራተኞችን ጨምረው የክፍያ መልዕክቶች እንዲያጋሩ ያስችሉዎታል'
                : 'Add employees to share payment messages and boost efficiency',
            style: TextStyle(
              fontSize: 12.5,
              color: AppColors.greyDark.withValues(alpha: 0.8),
              height: 1.4,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 18),
          // ✅ Animated button
          GestureDetector(
            onTap: onAddEmployee ?? onViewAll,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [AppColors.blue, Color(0xFF0D47A1)],
                ),
                borderRadius: BorderRadius.circular(14),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.blue.withValues(alpha: 0.3),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.person_add_rounded,
                    size: 18,
                    color: AppColors.white,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    isAmharic ? 'ሰራተኛ ይመዝግቡ' : 'Add Employee',
                    style: const TextStyle(
                      fontSize: 14,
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
