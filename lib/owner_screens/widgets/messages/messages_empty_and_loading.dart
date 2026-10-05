import 'package:flutter/material.dart';
import '../../../../core/core/app_colors.dart';

class MessagesEmptyState extends StatelessWidget {
  final bool isAmharic;
  final Future<void> Function() onRefresh;

  const MessagesEmptyState({
    super.key,
    required this.isAmharic,
    required this.onRefresh,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: AppColors.blue.withValues(alpha: 0.08),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.inbox_outlined,
              size: 32,
              color: AppColors.blue,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            isAmharic ? 'ምንም የክፍያ መልዕክት አልተገኘም' : 'No payment messages found',
            style: const TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w600,
              color: AppColors.black,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            isAmharic
                ? 'ሲደርስ በዚህ ቦታ ይታያል'
                : 'They will appear here when received',
            style: const TextStyle(fontSize: 12.5, color: AppColors.greyDark),
          ),
          const SizedBox(height: 18),
          GestureDetector(
            onTap: onRefresh,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.blue.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: AppColors.blue.withValues(alpha: 0.3),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.refresh_rounded,
                    size: 16,
                    color: AppColors.blue,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    isAmharic ? 'አድስ' : 'Refresh',
                    style: const TextStyle(
                      color: AppColors.blue,
                      fontWeight: FontWeight.w600,
                      fontSize: 13.5,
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

class MessagesSkeletonLoading extends StatelessWidget {
  const MessagesSkeletonLoading({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _bar(height: 44, radius: 14),
        const SizedBox(height: 10),
        Row(
          children: [
            _bar(height: 34, width: 72, radius: 20),
            const SizedBox(width: 8),
            _bar(height: 34, width: 88, radius: 20),
            const SizedBox(width: 8),
            _bar(height: 34, width: 72, radius: 20),
          ],
        ),
        const SizedBox(height: 12),
        _bar(height: 76, radius: 18),
        const SizedBox(height: 14),
        ...List.generate(
          4,
          (i) => Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _bar(height: 82, radius: 18),
          ),
        ),
      ],
    );
  }

  Widget _bar({required double height, double? width, required double radius}) {
    return Container(
      height: height,
      width: width ?? double.infinity,
      decoration: BoxDecoration(
        color: AppColors.greyLight,
        borderRadius: BorderRadius.circular(radius),
      ),
    );
  }
}
