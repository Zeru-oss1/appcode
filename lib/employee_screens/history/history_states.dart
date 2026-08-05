import 'package:flutter/material.dart';
import '../../core/core/app_colors.dart';

// ─── Beautiful Empty State ────────────────────────────────────────────────────

class EmptyHistoryState extends StatelessWidget {
  final bool isAmharic;
  const EmptyHistoryState({super.key, required this.isAmharic});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 64),
      child: Column(
        children: [
          // icon container
          Container(
            width: 88,
            height: 88,
            decoration: BoxDecoration(
              color: AppColors.blue.withValues(alpha: 0.07),
              shape: BoxShape.circle,
              border: Border.all(
                color: AppColors.blue.withValues(alpha: 0.12),
                width: 1.5,
              ),
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                const Icon(
                  Icons.receipt_long_rounded,
                  size: 40,
                  color: AppColors.blue,
                ),
                Positioned(
                  bottom: 14,
                  right: 14,
                  child: Container(
                    width: 20,
                    height: 20,
                    decoration: BoxDecoration(
                      color: AppColors.greyMedium,
                      shape: BoxShape.circle,
                      border: Border.all(color: AppColors.white, width: 2),
                    ),
                    child: const Icon(
                      Icons.search_off_rounded,
                      size: 12,
                      color: AppColors.white,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Text(
            isAmharic ? 'ምንም ክፍያ አልተገኘም' : 'No payments found',
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: AppColors.black,
              letterSpacing: -0.2,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            isAmharic
                ? 'ለዚህ ቀን ወይም ማጣሪያ ምንም ክፍያ የለም።\nሌላ ቀን ወይም ማጣሪያ ይሞክሩ።'
                : 'No transactions match your current\nfilter or date selection.',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 13,
              color: AppColors.greyMedium,
              height: 1.55,
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Skeleton Loading List ────────────────────────────────────────────────────

class HistorySkeletonList extends StatelessWidget {
  final int itemCount;
  const HistorySkeletonList({super.key, this.itemCount = 6});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // summary card skeleton
        _SummaryCardSkeleton(),
        const SizedBox(height: 10),
        // search bar skeleton
        Container(
          margin: const EdgeInsets.symmetric(horizontal: 16),
          height: 48,
          decoration: BoxDecoration(
            color: AppColors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.greyLight),
          ),
        ),
        const SizedBox(height: 10),
        // chips skeleton
        SizedBox(
          height: 34,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: 5,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (_, i) =>
                _ShimmerBox(width: i == 0 ? 56 : 80, height: 34, radius: 20),
          ),
        ),
        const SizedBox(height: 14),
        // section label
        Container(
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: const _ShimmerBox(width: 60, height: 12, radius: 6),
        ),
        // cards
        ...List.generate(itemCount, (_) => const _SkeletonCard()),
      ],
    );
  }
}

class _SummaryCardSkeleton extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      height: 110,
      decoration: BoxDecoration(
        color: AppColors.blue.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _ShimmerBox(width: 100, height: 10, radius: 5),
          const SizedBox(height: 10),
          const _ShimmerBox(width: 160, height: 28, radius: 8),
          const Spacer(),
          Row(
            children: [
              const _ShimmerBox(width: 80, height: 28, radius: 8),
              const SizedBox(width: 10),
              const _ShimmerBox(width: 80, height: 28, radius: 8),
            ],
          ),
        ],
      ),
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
  late final AnimationController _ctrl;
  late final Animation<double> _anim;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 950),
    )..repeat(reverse: true);
    _anim = CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _anim,
      builder: (context, _) {
        return Container(
          margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: AppColors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.greyLight),
          ),
          child: Row(
            children: [
              // avatar
              _shimmerBlock(44, 44, circle: false, radius: 14),
              const SizedBox(width: 12),
              // info
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _shimmerBlock(120, 13),
                    const SizedBox(height: 6),
                    _shimmerBlock(80, 10),
                    const SizedBox(height: 7),
                    _shimmerBlock(56, 18, radius: 20),
                  ],
                ),
              ),
              // amount
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  _shimmerBlock(60, 16),
                  const SizedBox(height: 4),
                  _shimmerBlock(40, 10),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _shimmerBlock(
    double width,
    double height, {
    bool circle = false,
    double radius = 6,
  }) {
    final opacity = 0.35 + (_anim.value * 0.35);
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: AppColors.greyLight.withValues(alpha: opacity),
        borderRadius: circle ? null : BorderRadius.circular(radius),
        shape: circle ? BoxShape.circle : BoxShape.rectangle,
      ),
    );
  }
}

// ─── Generic Shimmer Box ──────────────────────────────────────────────────────

class _ShimmerBox extends StatelessWidget {
  final double width;
  final double height;
  final double radius;
  const _ShimmerBox({
    required this.width,
    required this.height,
    this.radius = 6,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: AppColors.greyLight,
        borderRadius: BorderRadius.circular(radius),
      ),
    );
  }
}
