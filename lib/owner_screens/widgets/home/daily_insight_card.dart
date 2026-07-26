import 'package:flutter/material.dart';
import 'package:paybirr/core/core/app_colors.dart';

class TodayActivityCard extends StatefulWidget {
  final bool isAmharic;
  final int totalIncoming;
  final int forwardedCount;
  final int pendingCount;
  final int activeEmployeesCount;
  final int changePercent;

  const TodayActivityCard({
    super.key,
    required this.isAmharic,
    required this.totalIncoming,
    required this.forwardedCount,
    required this.pendingCount,
    required this.activeEmployeesCount,
    required this.changePercent,
  });

  @override
  State<TodayActivityCard> createState() => _TodayActivityCardState();
}

class _TodayActivityCardState extends State<TodayActivityCard>
    with SingleTickerProviderStateMixin {
  static const Color primaryBlue = AppColors.blue;
  static const Color secondaryTeal = Color(0xFF009B8C);
  static const Color successGreen = AppColors.success;
  static const Color warningOrange = AppColors.pending;
  static const Color textDark = AppColors.black;
  static const Color textGrey = AppColors.greyDark;

  late AnimationController _graphController;
  late Animation<double> _graphAnimation;

  @override
  void initState() {
    super.initState();
    _graphController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    );
    _graphAnimation = CurvedAnimation(
      parent: _graphController,
      curve: Curves.easeOutCubic,
    );
    Future.delayed(const Duration(milliseconds: 200), () {
      if (mounted) _graphController.forward();
    });
  }

  @override
  void dispose() {
    _graphController.dispose();
    super.dispose();
  }

  String _getFormattedDate() {
    final now = DateTime.now();
    final months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${months[now.month - 1]} ${now.day}';
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16), // Padding ቀንሷል (ከ 20 ወደ 16)
      decoration: BoxDecoration(
        color: AppColors.blue,
        borderRadius: BorderRadius.circular(18), // ጠርዙ ትንሽ አነስ ብሏል
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 15,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. TOP HEADER
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(5),
                    decoration: BoxDecoration(
                      color: AppColors.white.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const Icon(
                      Icons.analytics_rounded,
                      color: AppColors.white,
                      size: 14,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    widget.isAmharic ? 'የዛሬ እንቅስቃሴ' : "Today's Activity",
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: AppColors.white,
                    ),
                  ),
                ],
              ),
              Text(
                _getFormattedDate(),
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: AppColors.white.withValues(alpha: 0.75),
                ),
              ),
            ],
          ),

          const SizedBox(height: 12), // ክፍተት ቀንሷል
          // 2. MAIN NUMBER
          TweenAnimationBuilder<int>(
            tween: IntTween(begin: 0, end: widget.totalIncoming),
            duration: const Duration(seconds: 1),
            curve: Curves.easeOutCubic,
            builder: (context, value, child) {
              return Text(
                value.toString(),
                style: const TextStyle(
                  fontSize: 32, // የቁጥሩ መጠን ቀንሷል (ከ 42 ወደ 32)
                  height: 1.0,
                  fontWeight: FontWeight.w800,
                  color: AppColors.white,
                ),
              );
            },
          ),
          const SizedBox(height: 2),
          Text(
            widget.isAmharic ? 'የክፍያ መልዕክቶች' : 'Payment Messages',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: AppColors.white.withValues(alpha: 0.7),
            ),
          ),

          const SizedBox(height: 12), // ክፍተት ቀንሷል
          Divider(
            color: AppColors.white.withValues(alpha: 0.15),
            thickness: 1.2,
          ),
          const SizedBox(height: 10), // ክፍተት ቀንሷል
          // 3. COMPACT STATS
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _buildCompactStat(
                icon: Icons.check_circle_rounded,
                color: const Color(
                  0xFF4ADE80,
                ), // lighter success green for dark/blue bg
                label: widget.isAmharic ? 'የተላለፉ' : 'Forwarded',
                value: widget.forwardedCount,
              ),
              _buildCompactStat(
                icon: Icons.hourglass_top_rounded,
                color: const Color(
                  0xFFFBBF24,
                ), // lighter warning orange for dark/blue bg
                label: widget.isAmharic ? 'በመጠባበቅ' : 'Pending',
                value: widget.pendingCount,
              ),
              _buildCompactStat(
                icon: Icons.people_alt_rounded,
                color: AppColors.white,
                label: widget.isAmharic ? 'ሰራተኞች' : 'Employees',
                value: widget.activeEmployeesCount,
              ),
            ],
          ),

          const SizedBox(height: 16), // ክፍተት ቀንሷል
          // 4. DAILY INSIGHT
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.white.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: AppColors.white.withValues(alpha: 0.08),
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            widget.changePercent >= 0
                                ? Icons.trending_up_rounded
                                : Icons.trending_down_rounded,
                            color: widget.changePercent >= 0
                                ? const Color(0xFF4ADE80)
                                : const Color(0xFFFBBF24),
                            size: 14,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            widget.isAmharic ? 'የንግድ ትንታኔ' : 'Business Insight',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: AppColors.white,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _getInsightText(),
                        style: TextStyle(
                          fontSize: 11,
                          color: AppColors.white.withValues(alpha: 0.75),
                          height: 1.3,
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(width: 12),
                _buildMiniGraph(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCompactStat({
    required IconData icon,
    required Color color,
    required String label,
    required int value,
  }) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 12, color: color),
        const SizedBox(width: 4),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 10,
                color: AppColors.white.withValues(alpha: 0.7),
              ),
            ),
            TweenAnimationBuilder<int>(
              tween: IntTween(begin: 0, end: value),
              duration: const Duration(seconds: 1),
              builder: (context, val, child) {
                return Text(
                  val.toString(),
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: AppColors.white,
                  ),
                );
              },
            ),
          ],
        ),
      ],
    );
  }

  String _getInsightText() {
    bool isUp = widget.changePercent >= 0;
    int percent = widget.changePercent.abs();

    if (widget.isAmharic) {
      return 'ዛሬ ከትናንት $percent% ${isUp ? 'በላይ' : 'በታች'} የክፍያ መልዕክት ተላልፏል።';
    } else {
      return '${isUp ? 'Up' : 'Down'} $percent% vs yesterday in forwarded messages.';
    }
  }

  Widget _buildMiniGraph() {
    final List<double> dayHeights = [0.4, 0.7, 0.5, 0.8, 0.6, 0.9, 1.0];

    return SizedBox(
      height: 28, // ግራፉ አነስ ብሏል
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        mainAxisSize: MainAxisSize.min,
        children: List.generate(dayHeights.length, (index) {
          bool isToday = index == dayHeights.length - 1;
          return AnimatedBuilder(
            animation: _graphAnimation,
            builder: (context, child) {
              return Container(
                width: 5, // የግራፉ ውፍረት ቀንሷል
                height: 28 * (dayHeights[index] * _graphAnimation.value),
                margin: const EdgeInsets.only(left: 3),
                decoration: BoxDecoration(
                  gradient: isToday
                      ? const LinearGradient(
                          colors: [
                            AppColors.white,
                            Color(0xFF38BDF8),
                          ], // beautiful white-to-light-blue gradient for blue bg
                          begin: Alignment.bottomCenter,
                          end: Alignment.topCenter,
                        )
                      : null,
                  color: isToday
                      ? null
                      : AppColors.white.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(2),
                ),
              );
            },
          );
        }),
      ),
    );
  }
}
