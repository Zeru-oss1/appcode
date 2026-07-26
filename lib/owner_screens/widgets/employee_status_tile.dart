import 'package:flutter/material.dart';

enum EmployeeLiveStatus { online, offline, waitingApproval, pending }

class EmployeeStatusTile extends StatelessWidget {
  final String name;
  final EmployeeLiveStatus status;
  final String lastActive;
  final int todayCount;
  final bool isAmharic;

  const EmployeeStatusTile({
    super.key,
    required this.name,
    required this.status,
    required this.lastActive,
    required this.todayCount,
    required this.isAmharic,
  });

  Color get _statusColor {
    switch (status) {
      case EmployeeLiveStatus.online:
        return const Color(0xFF16A34A);
      case EmployeeLiveStatus.offline:
        return Colors.grey;
      case EmployeeLiveStatus.waitingApproval:
      case EmployeeLiveStatus.pending:
        return const Color(0xFFF59E0B);
    }
  }

  String get _statusLabel {
    switch (status) {
      case EmployeeLiveStatus.online:
        return 'Online';
      case EmployeeLiveStatus.offline:
        return 'Offline';
      case EmployeeLiveStatus.waitingApproval:
        return isAmharic ? 'ማጽደቅ ይጠብቃል' : 'Waiting Approval';
      case EmployeeLiveStatus.pending:
        return isAmharic ? 'በመጠባበቅ ላይ' : 'Pending';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          Stack(
            children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: const Color(0xFF0052CC).withValues(alpha: 0.1),
                child: const Icon(Icons.person, color: Color(0xFF0052CC)),
              ),
              Positioned(
                right: 0,
                bottom: 0,
                child: Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: _statusColor,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 1.5),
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
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '$_statusLabel • $lastActive',
                  style: TextStyle(fontSize: 11.5, color: Colors.grey.shade600),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '$todayCount',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                  color: Color(0xFF0052CC),
                ),
              ),
              Text(
                isAmharic ? 'ዛሬ' : 'today',
                style: TextStyle(fontSize: 10, color: Colors.grey.shade500),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
