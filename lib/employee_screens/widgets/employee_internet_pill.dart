import 'package:flutter/material.dart';
import '../../owner_screens/widgets/home/status_indicators/connection_badge.dart';

class EmployeeInternetPill extends StatelessWidget {
  const EmployeeInternetPill({
    super.key,
    required this.monitor,
    required this.isAmharic,
  });

  final InternetConnectionMonitor monitor;
  final bool isAmharic;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 14),
      child: ConnectionBadge(
        monitor: monitor,
        isAmharic: isAmharic,
        builder: (context, status, label) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Colors.white.withValues(alpha: 0.35)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.circle,
                size: 8,
                color: status == NetStatus.connected
                    ? Colors.greenAccent.shade400
                    : Colors.white54,
              ),
              const SizedBox(width: 5),
              Text(
                label,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
