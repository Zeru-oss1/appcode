import 'package:flutter/material.dart';
import '../../../core/core/app_colors.dart';
import '../../../services/app_session.dart';

enum EmployeeConnectionKind { accepted, pending, unknown }

/// O103: only the server connection `status` is known; nobody measures
/// whether the employee is online, so the owner is never told so.
({EmployeeConnectionKind kind, String label}) employeeConnectionStatus(
  Map<String, dynamic> employee,
  bool isAmharic,
) {
  final status = employee['status'];
  if (employee['isPending'] == true || status == 'pending') {
    return (
      kind: EmployeeConnectionKind.pending,
      label: isAmharic ? 'ግንኙነት በመጠባበቅ ላይ' : 'Pending',
    );
  }
  if (status == 'accepted') {
    final shop = AppSession.businessName.trim();
    return (
      kind: EmployeeConnectionKind.accepted,
      label: isAmharic
          ? (shop.isEmpty ? 'ከሱቁ ጋር ተገናኝቷል' : 'ከ$shop ሱቁ ጋር ተገናኝቷል')
          : (shop.isEmpty ? 'Connected to the shop' : 'Connected to $shop'),
    );
  }
  return (
    kind: EmployeeConnectionKind.unknown,
    label: isAmharic ? 'ሁኔታው አልታወቀም' : 'Status unknown',
  );
}

class EmployeeListCard extends StatelessWidget {
  final bool isAmharic;
  final Map<String, dynamic> employee;
  final int index;
  final VoidCallback onManage;
  final VoidCallback onCancelOrRemove;

  /// false ሲሆን "አስተካክል" / "ሰርዝ" buttons አይታዩም (home page ላይ ይጠቀም)
  final bool showActions;

  const EmployeeListCard({
    super.key,
    required this.isAmharic,
    required this.employee,
    required this.index,
    required this.onManage,
    required this.onCancelOrRemove,
    this.showActions = true,
  });

  @override
  Widget build(BuildContext context) {
    final bool isPending = employee['isPending'] == true;
    final bool isPaused = employee['isPaused'] == true;
    final connection = employeeConnectionStatus(employee, isAmharic);
    final bool isConnected =
        connection.kind == EmployeeConnectionKind.accepted;

    final String name =
        employee['name'] ?? (isAmharic ? 'ስም በመጠበቅ ላይ' : 'Name pending');
    final String? role = employee['role'] as String?;
    final String roleLabel = (role != null && role.trim().isNotEmpty)
        ? role.trim()
        : (isAmharic ? 'ድርሻ አልተመዘገበም' : 'No role assigned');

    // status chip values
    final Color statusColor;
    final String statusLabel;
    if (connection.kind == EmployeeConnectionKind.pending) {
      statusColor = AppColors.pending;
      statusLabel = connection.label;
    } else if (isPaused) {
      statusColor = AppColors.greyMedium;
      statusLabel = isAmharic ? 'ለጊዜው ቆሟል' : 'Paused';
    } else if (isConnected) {
      statusColor = AppColors.success;
      statusLabel = connection.label;
    } else {
      statusColor = AppColors.greyMedium;
      statusLabel = connection.label;
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.greyLight),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 12,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: isPending ? null : onManage,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 13, 14, 16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                // ── Avatar + online dot + index number ───────────────────
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    CircleAvatar(
                      radius: 22,
                      backgroundColor: AppColors.blue.withValues(alpha: 0.1),
                      child: Text(
                        name.isNotEmpty ? name[0].toUpperCase() : '?',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          color: AppColors.blue,
                          fontSize: 16,
                        ),
                      ),
                    ),
                    if (!isPending)
                      Positioned(
                        right: 0,
                        bottom: 0,
                        child: Container(
                          width: 11,
                          height: 11,
                          decoration: BoxDecoration(
                            color: isConnected
                                ? AppColors.success
                                : AppColors.greyMedium,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: AppColors.white,
                              width: 2,
                            ),
                          ),
                        ),
                      ),
                    // ── ተራ ቁጥር — avatar ታች-ግራ ───────────────────────────
                    Positioned(
                      left: 0,
                      bottom: -6,
                      child: Container(
                        width: 18,
                        height: 18,
                        decoration: BoxDecoration(
                          color: AppColors.blue,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: AppColors.white,
                            width: 1.5,
                          ),
                        ),
                        child: Center(
                          child: Text(
                            '$index',
                            style: const TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: AppColors.white,
                              height: 1,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(width: 12),

                // ── Name / Role / Status ──────────────────────────────────
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          Expanded(
                            child: Text(
                              name,
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 14.5,
                                color: AppColors.black,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        roleLabel,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.greyDark,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),

                      // Work hours: never show a guessed schedule.
                      Builder(
                        builder: (_) {
                          final startH = employee['workStartHour'];
                          final startM = employee['workStartMinute'];
                          final endH = employee['workEndHour'];
                          final endM = employee['workEndMinute'];
                          String formatTime(int hour, int minute) =>
                              '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';
                          final label = startH is int &&
                                  startM is int &&
                                  endH is int &&
                                  endM is int
                              ? '${formatTime(startH, startM)} – ${formatTime(endH, endM)}'
                              : (isAmharic
                                    ? 'የስራ ሰዓት አልተሞላም'
                                    : 'Work hours not set');
                          return Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.access_time_rounded,
                                  size: 11,
                                  color: AppColors.blue,
                                ),
                                const SizedBox(width: 3),
                                Flexible(
                                  child: Text(
                                    label,
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: AppColors.greyDark,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),

                      // ── Allowed banks (ካለ ብቻ) ───────────────────────────
                      Builder(
                        builder: (_) {
                          final List<dynamic> banks =
                              (employee['allowedBanks'] as List?)
                                  ?.whereType<String>()
                                  .toList() ??
                              [];
                          if (banks.isEmpty) return const SizedBox.shrink();
                          return Padding(
                            padding: const EdgeInsets.only(top: 3),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.account_balance_rounded,
                                  size: 11,
                                  color: AppColors.blue,
                                ),
                                const SizedBox(width: 3),
                                Expanded(
                                  child: Text(
                                    banks.join(' · '),
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: AppColors.greyDark,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),

                      const SizedBox(height: 6),
                      // Status chip
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: statusColor.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          statusLabel,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.bold,
                            color: statusColor,
                          ),
                        ),
                      ),
                      if (isPending) ...[
                        const SizedBox(height: 5),
                        Text(
                          isAmharic
                              ? 'ሰራተኛው PayBirr ከፍቶ ጥያቄውን እስኪቀበል ይጠብቁ'
                              : 'Waiting for the employee to accept via PayBirr',
                          style: const TextStyle(
                            fontSize: 11,
                            color: AppColors.greyDark,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 10),

                // ── Action button ─────────────────────────────────────────
                if (showActions)
                  if (isPending)
                    _outlineBtn(
                      label: isAmharic ? 'ሰርዝ' : 'Cancel',
                      color: AppColors.error,
                      onTap: onCancelOrRemove,
                    )
                  else
                    _filledBtn(
                      label: isAmharic ? 'አስተካክል' : 'Edit',
                      onTap: onManage,
                    ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _filledBtn({required String label, required VoidCallback onTap}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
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
        child: Text(
          label,
          style: const TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.bold,
            color: AppColors.white,
          ),
        ),
      ),
    );
  }

  Widget _outlineBtn({
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.07),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: color.withValues(alpha: 0.35)),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.bold,
            color: color,
          ),
        ),
      ),
    );
  }
}
