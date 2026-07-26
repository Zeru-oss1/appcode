import 'package:flutter/material.dart';

class EmployeeListCard extends StatelessWidget {
  final bool isAmharic;
  final Map<String, dynamic> employee;
  final VoidCallback onManage;
  final VoidCallback onCancelOrRemove;

  const EmployeeListCard({
    super.key,
    required this.isAmharic,
    required this.employee,
    required this.onManage,
    required this.onCancelOrRemove,
  });

  static const Color primaryColor = Color(0xFF0052CC);
  static const Color successColor = Color(0xFF16A34A);
  static const Color warningColor = Color(0xFFF59E0B);

  @override
  Widget build(BuildContext context) {
    bool isPending = employee['isPending'] == true;
    bool isOnline = employee['isOnline'] == true;
    bool isPaused = employee['isPaused'] == true;
    String name =
        employee['name'] ?? (isAmharic ? 'ስም በመጠበቅ ላይ' : 'Name pending');
    String permissionType = employee['permissionType'];

    String permissionLabel;
    if (permissionType == 'all') {
      permissionLabel = isAmharic
          ? 'ሁሉንም የክፍያ መልዕክቶች ይቀበላል'
          : 'Receives all payment messages';
    } else if (permissionType == 'threshold') {
      permissionLabel = isAmharic
          ? 'ከተወሰነ መጠን በታች ብቻ'
          : 'Only below a set amount';
    } else {
      permissionLabel = isAmharic
          ? 'በእጅ ማጽደቅ ያስፈልጋል'
          : 'Manual approval required';
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE5E7EB)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Stack(
                children: [
                  CircleAvatar(
                    radius: 24,
                    backgroundColor: primaryColor.withValues(alpha: 0.1),
                    child: Text(
                      employee['name'] != null ? name[0].toUpperCase() : '👤',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        color: primaryColor,
                        fontSize: 17,
                      ),
                    ),
                  ),
                  if (!isPending)
                    Positioned(
                      right: 0,
                      bottom: 0,
                      child: Container(
                        width: 12,
                        height: 12,
                        decoration: BoxDecoration(
                          color: isOnline ? successColor : Colors.grey.shade400,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 2),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color:
                                (isPending
                                        ? warningColor
                                        : (isOnline
                                              ? successColor
                                              : Colors.grey))
                                    .withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            isPending
                                ? (isAmharic
                                      ? 'ግንኙነት በመጠበቅ ላይ'
                                      : 'Waiting Approval')
                                : (isOnline
                                      ? (isAmharic ? 'ንቁ' : 'Online')
                                      : (isAmharic ? 'ኦፍላይን' : 'Offline')),
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.bold,
                              color: isPending
                                  ? warningColor
                                  : (isOnline
                                        ? successColor
                                        : Colors.grey.shade600),
                            ),
                          ),
                        ),
                        if (isPaused) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.grey.shade200,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              isAmharic ? 'ለጊዜው ቆሟል' : 'Paused',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.bold,
                                color: Colors.grey.shade700,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (!isPending) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFFF7F9FC),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.shield_outlined,
                    size: 14,
                    color: primaryColor,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      permissionLabel,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: Colors.grey.shade700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
          ] else ...[
            Text(
              isAmharic
                  ? 'ሰራተኛው PayBirr ከፍቶ ጥያቄውን እስኪቀበል ይጠብቁ'
                  : 'Waiting for the employee to accept via PayBirr',
              style: TextStyle(fontSize: 11.5, color: Colors.grey.shade600),
            ),
            const SizedBox(height: 10),
          ],
          Row(
            children: [
              if (isPending)
                Expanded(
                  child: OutlinedButton(
                    onPressed: onCancelOrRemove,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.red,
                      side: const BorderSide(color: Colors.red),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: Text(
                      isAmharic ? 'ጥያቄ ሰርዝ' : 'Cancel Request',
                      style: const TextStyle(fontSize: 12.5),
                    ),
                  ),
                )
              else
                Expanded(
                  child: Container(
                    height: 40,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(10),
                      gradient: const LinearGradient(
                        colors: [primaryColor, Color(0xFF009B8C)],
                      ),
                    ),
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: onManage,
                        child: Center(
                          child: Text(
                            isAmharic ? 'ያስተዳድሩ' : 'Manage',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
