import 'package:flutter/material.dart';

class EmployeeStatusSection extends StatelessWidget {
  final bool isAmharic;
  final List<Map<String, dynamic>> employees;
  final VoidCallback? onViewAll;

  const EmployeeStatusSection({
    super.key,
    required this.isAmharic,
    required this.employees,
    this.onViewAll,
  });

  static const Color primaryColor = Color(0xFF0052CC);
  static const Color successColor = Color(0xFF16A34A);
  static const Color warningColor = Color(0xFFF59E0B);

  Map<String, dynamic> _statusInfo(String status) {
    switch (status) {
      case 'online':
        return {'color': successColor, 'labelAm': 'ንቁ', 'labelEn': 'Online'};
      case 'waiting':
        return {
          'color': warningColor,
          'labelAm': 'ማጽደቅ በመጠባበቅ ላይ',
          'labelEn': 'Waiting Approval',
        };
      default:
        return {
          'color': Colors.grey.shade500,
          'labelAm': 'ኦፍላይን',
          'labelEn': 'Offline',
        };
    }
  }

  String _lastActiveText(Map<String, dynamic> e) {
    if (e['status'] == 'online') return isAmharic ? 'አሁን ንቁ' : 'Active now';
    if (e['status'] == 'waiting') {
      return isAmharic ? 'ገና አልገባም' : 'Not joined yet';
    }
    int? minutes = e['lastActiveMinutesAgo'];
    if (minutes == null) return '';
    return isAmharic ? '$minutes ደቂቃ በፊት ንቁ ነበር' : '$minutes min ago';
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '👥 ${isAmharic ? 'የሰራተኞች ሁኔታ' : 'Employee Status'}',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                ),
              ),
              GestureDetector(
                onTap: onViewAll,
                child: Text(
                  isAmharic ? 'ሁሉንም ይመልከቱ →' : 'View all →',
                  style: const TextStyle(
                    color: primaryColor,
                    fontWeight: FontWeight.bold,
                    fontSize: 12.5,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (employees.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Text(
                isAmharic ? 'ገና ምንም ሰራተኛ አልተጨመረም' : 'No employees added yet',
                style: TextStyle(fontSize: 12.5, color: Colors.grey.shade500),
              ),
            )
          else
            ...employees.map((e) {
              final info = _statusInfo(e['status']);
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 7),
                child: Row(
                  children: [
                    Stack(
                      children: [
                        CircleAvatar(
                          radius: 19,
                          backgroundColor: primaryColor.withValues(alpha: 0.1),
                          child: const Icon(
                            Icons.person,
                            color: primaryColor,
                            size: 19,
                          ),
                        ),
                        Positioned(
                          right: 0,
                          bottom: 0,
                          child: Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(
                              color: info['color'] as Color,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: Colors.white,
                                width: 1.5,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            e['name'],
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 13.5,
                            ),
                          ),
                          Text(
                            '${isAmharic ? info['labelAm'] : info['labelEn']} • ${_lastActiveText(e)}',
                            style: TextStyle(
                              fontSize: 11,
                              color: Colors.grey.shade600,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          '${e['todayCount']}',
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                            color: primaryColor,
                          ),
                        ),
                        Text(
                          isAmharic ? 'ዛሬ' : 'today',
                          style: TextStyle(
                            fontSize: 9.5,
                            color: Colors.grey.shade500,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }
}
