import 'package:flutter/material.dart';

class EmployeeActivityCard extends StatelessWidget {
  final bool isAmharic;
  final int todayCount;
  final VoidCallback onViewDetails;

  const EmployeeActivityCard({
    super.key,
    required this.isAmharic,
    required this.todayCount,
    required this.onViewDetails,
  });

  static const Color primaryColor = Color(0xFF0052CC);

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE5E7EB)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: primaryColor.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.bar_chart_rounded,
              color: primaryColor,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isAmharic ? 'ዛሬ የተቀበላቸው' : 'Received Today',
                  style: TextStyle(fontSize: 11.5, color: Colors.grey.shade600),
                ),
                const SizedBox(height: 2),
                Text(
                  isAmharic
                      ? '$todayCount የክፍያ መልዕክቶች'
                      : '$todayCount payment messages',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 14.5,
                  ),
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: onViewDetails,
            child: Text(
              isAmharic ? 'ዝርዝር ይመልከቱ' : 'View details',
              style: TextStyle(fontSize: 12.5, color: Colors.blue.shade600),
            ),
          ),
        ],
      ),
    );
  }
}

class PauseEmployeeSwitch extends StatelessWidget {
  final bool isAmharic;
  final bool isPaused;
  final ValueChanged<bool> onChanged;

  const PauseEmployeeSwitch({
    super.key,
    required this.isAmharic,
    required this.isPaused,
    required this.onChanged,
  });

  static const Color primaryColor = Color(0xFF0052CC);

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE5E7EB)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  isAmharic ? 'ለጊዜው አቁም' : 'Pause for now',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 14.5,
                  ),
                ),
              ),
              Switch(
                value: isPaused,
                activeThumbColor: primaryColor,
                onChanged: onChanged,
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            isAmharic
                ? 'ሲያቆሙት ሰራተኛው አዲስ የክፍያ መልዕክት አያገኝም። እረፍት ወይም ከስራ ውጪ ሲሆኑ ይጠቀሙት።'
                : 'When paused, the employee will not receive new payment messages. Use this when they are off duty or on leave.',
            style: TextStyle(
              fontSize: 11.5,
              color: Colors.grey.shade600,
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }
}

class DangerZoneCard extends StatelessWidget {
  final bool isAmharic;
  final VoidCallback onRemove;

  const DangerZoneCard({
    super.key,
    required this.isAmharic,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onRemove,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: const Color(0xFFDC2626).withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: const Color(0xFFDC2626).withValues(alpha: 0.3),
          ),
        ),
        child: Row(
          children: [
            const Icon(
              Icons.person_remove_alt_1_rounded,
              color: Color(0xFFDC2626),
              size: 20,
            ),
            const SizedBox(width: 10),
            Text(
              isAmharic ? 'ሰራተኛውን አስወግድ' : 'Remove Employee',
              style: const TextStyle(
                color: Color(0xFFDC2626),
                fontWeight: FontWeight.bold,
                fontSize: 14,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
