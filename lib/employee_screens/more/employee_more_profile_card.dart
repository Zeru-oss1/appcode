import 'package:flutter/material.dart';
import '../../core/core/app_colors.dart';
import '../../owner_screens/widgets/home/status_indicators/connection_badge.dart';
import '../../shared_widgets/paybirr_id_chip.dart';

class EmployeeMoreProfileCard extends StatelessWidget {
  final String fullName;
  final String phoneNumber;
  final InternetConnectionMonitor internetMonitor;
  final String? avatarUrl;
  final bool isAmharic;
  final String userPaybirrId;
  final String shopPaybirrId;

  const EmployeeMoreProfileCard({
    super.key,
    required this.fullName,
    required this.phoneNumber,
    required this.internetMonitor,
    this.avatarUrl,
    this.isAmharic = false,
    this.userPaybirrId = '',
    this.shopPaybirrId = '',
  });

  Color _statusColor(NetStatus status) => switch (status) {
    NetStatus.connected => AppColors.success,
    NetStatus.none => AppColors.error,
    NetStatus.connecting || NetStatus.unknown => AppColors.greyDark,
  };

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        children: [
          Stack(
            children: [
              CircleAvatar(
                radius: 32,
                backgroundColor: AppColors.blue.withValues(alpha: 0.1),
                backgroundImage: avatarUrl != null
                    ? NetworkImage(avatarUrl!)
                    : null,
                child: avatarUrl == null
                    ? Text(
                        fullName.isNotEmpty ? fullName[0] : '?',
                        style: const TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                          color: AppColors.blue,
                        ),
                      )
                    : null,
              ),
              Positioned(
                right: 0,
                bottom: 0,
                child: ListenableBuilder(
                  listenable: internetMonitor,
                  builder: (context, _) => Visibility(
                    visible: internetMonitor.visible,
                    child: Container(
                      key: const ValueKey('employee-avatar-connection'),
                      width: 14,
                      height: 14,
                      decoration: BoxDecoration(
                        color: _statusColor(internetMonitor.status),
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 2),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  fullName,
                  style: const TextStyle(
                    fontSize: 16.5,
                    fontWeight: FontWeight.bold,
                    color: AppColors.black,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  phoneNumber,
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppColors.greyDark,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    ConnectionBadge(
                      monitor: internetMonitor,
                      isAmharic: isAmharic,
                      builder: (context, status, label) => Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 7,
                            height: 7,
                            decoration: BoxDecoration(
                              color: _statusColor(status),
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 5),
                          Flexible(
                            child: Text(
                              label,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: _statusColor(status),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (userPaybirrId.isNotEmpty || shopPaybirrId.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      if (userPaybirrId.isNotEmpty)
                        PaybirrIdChip(
                          label: isAmharic ? 'መለያ' : 'ID',
                          id: userPaybirrId,
                          copiedMessage: isAmharic
                              ? 'የተጠቃሚ ID ተቀድቷል'
                              : 'User ID copied',
                        ),
                      if (shopPaybirrId.isNotEmpty)
                        PaybirrIdChip(
                          label: isAmharic ? 'ሱቅ' : 'Shop',
                          id: shopPaybirrId,
                          copiedMessage: isAmharic
                              ? 'የሱቅ ID ተቀድቷል'
                              : 'Shop ID copied',
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
