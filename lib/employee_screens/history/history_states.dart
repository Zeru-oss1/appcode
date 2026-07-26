import 'package:flutter/material.dart';
import '../../core/core/app_colors.dart';

class EmptyHistoryState extends StatelessWidget {
  final bool isAmharic;
  const EmptyHistoryState({super.key, required this.isAmharic});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 80),
      child: Column(
        children: [
          const Icon(
            Icons.receipt_long_outlined,
            size: 56,
            color: AppColors.greyMedium,
          ),
          const SizedBox(height: 14),
          Text(
            isAmharic ? 'ምንም የክፍያ ታሪክ አልተገኘም።' : 'No payment history found.',
            style: const TextStyle(
              fontSize: 14,
              color: AppColors.greyDark,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

class HistorySkeletonList extends StatelessWidget {
  final int itemCount;
  const HistorySkeletonList({super.key, this.itemCount = 6});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: List.generate(itemCount, (index) => const _SkeletonCard()),
    );
  }
}

class _SkeletonCard extends StatefulWidget {
  const _SkeletonCard();
  @override
  State<_SkeletonCard> createState() => _SkeletonCardState();
}

class _SkeletonCardState extends State<_SkeletonCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final opacity = 0.4 + (_controller.value * 0.3);
        return Container(
          margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.white,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            children: [
              _block(40, 40, opacity, circle: true),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _block(100, 12, opacity),
                    const SizedBox(height: 8),
                    _block(70, 10, opacity),
                  ],
                ),
              ),
              _block(60, 16, opacity),
            ],
          ),
        );
      },
    );
  }

  Widget _block(
    double width,
    double height,
    double opacity, {
    bool circle = false,
  }) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: AppColors.greyLight.withValues(alpha: opacity),
        borderRadius: circle ? null : BorderRadius.circular(6),
        shape: circle ? BoxShape.circle : BoxShape.rectangle,
      ),
    );
  }
}
