import 'dart:async';
import 'package:flutter/material.dart';
import '../../../core/core/app_colors.dart';
import '../../../services/ethiopian_date_formatter.dart';

// ─────────────────────────────────────────────────────────────────────────────
// TodayActivityCard — compact premium analytics card (≤ 180 px height target)
// ─────────────────────────────────────────────────────────────────────────────

class TodayActivityCard extends StatefulWidget {
  final bool isAmharic;
  final int totalIncoming;
  final int forwardedCount;
  final int pendingCount;
  final int failedCount;
  final int activeEmployeesCount;
  final int changePercent;
  final VoidCallback? onInsightTap;

  const TodayActivityCard({
    super.key,
    required this.isAmharic,
    required this.totalIncoming,
    required this.forwardedCount,
    required this.pendingCount,
    required this.failedCount,
    required this.activeEmployeesCount,
    required this.changePercent,
    this.onInsightTap,
  });

  @override
  State<TodayActivityCard> createState() => _TodayActivityCardState();
}

class _TodayActivityCardState extends State<TodayActivityCard>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _fadeIn;
  late Animation<double> _slideUp;
  // Fires just after midnight so the date pill never shows yesterday's date.
  Timer? _midnightTimer;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    );
    _fadeIn = CurvedAnimation(parent: _ctrl, curve: Curves.easeOut);
    _slideUp = Tween<double>(
      begin: 10,
      end: 0,
    ).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOutCubic));
    Future.delayed(const Duration(milliseconds: 100), () {
      if (mounted) _ctrl.forward();
    });
    _scheduleMidnightRefresh();
  }

  void _scheduleMidnightRefresh() {
    _midnightTimer?.cancel();
    final now = DateTime.now();
    final nextMidnight = DateTime(now.year, now.month, now.day + 1);
    _midnightTimer = Timer(
      nextMidnight.difference(now) + const Duration(seconds: 1),
      () {
        if (!mounted) return;
        setState(() {});
        _scheduleMidnightRefresh();
      },
    );
  }

  @override
  void dispose() {
    _midnightTimer?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  // ── Ethiopian calendar ───────────────────────────────────────
  // Month names come from the shared formatter (same spelling everywhere).
  String _getFormattedDate() => EthiopianDateFormatter.compact(
    DateTime.now(),
    isAmharic: widget.isAmharic,
  );

  // ── Build ─────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final bool isUp = widget.changePercent >= 0;
    final int pct = widget.changePercent.abs();

    return AnimatedBuilder(
      animation: _ctrl,
      builder: (_, child) => Opacity(
        opacity: _fadeIn.value,
        child: Transform.translate(
          offset: Offset(0, _slideUp.value),
          child: child,
        ),
      ),
      child: Container(
        width: double.infinity,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          color: AppColors.blue,
          boxShadow: [
            BoxShadow(
              color: AppColors.blue.withValues(alpha: 0.28),
              blurRadius: 20,
              offset: const Offset(0, 8),
              spreadRadius: -2,
            ),
          ],
        ),
        child: Stack(
          children: [
            // ── subtle mesh decoration ──
            Positioned(
              top: -28,
              right: -28,
              child: Container(
                width: 110,
                height: 110,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.white.withValues(alpha: 0.05),
                ),
              ),
            ),
            Positioned(
              bottom: -20,
              left: -20,
              child: Container(
                width: 80,
                height: 80,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.white.withValues(alpha: 0.04),
                ),
              ),
            ),

            // ── main content ──
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // ── Row 1: date + title ──────────────────────
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      // Calendar pill
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.white.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.calendar_today_rounded,
                              size: 10,
                              color: AppColors.white.withValues(alpha: 0.80),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              _getFormattedDate(),
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                                color: AppColors.white.withValues(alpha: 0.85),
                                letterSpacing: 0.2,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Spacer(),
                      Text(
                        widget.isAmharic ? 'የዛሬ እንቅስቃሴ' : "Today's Activity",
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: AppColors.white.withValues(alpha: 0.75),
                          letterSpacing: 0.3,
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 10),

                  // ── Row 2: big total + 3 stats ───────────────
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        // Total block
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            TweenAnimationBuilder<int>(
                              tween: IntTween(
                                begin: 0,
                                end: widget.totalIncoming,
                              ),
                              duration: const Duration(milliseconds: 900),
                              curve: Curves.easeOutCubic,
                              builder: (_, v, __) => Text(
                                v.toString(),
                                style: const TextStyle(
                                  fontSize: 38,
                                  height: 1.0,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.white,
                                  letterSpacing: -1,
                                ),
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              widget.isAmharic
                                  ? 'ጠቅላላ መልዕክቶች'
                                  : 'Total Messages',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w500,
                                color: AppColors.white.withValues(alpha: 0.65),
                                letterSpacing: 0.1,
                              ),
                            ),
                          ],
                        ),

                        // Thin vertical divider
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          child: Container(
                            width: 1,
                            height: 44,
                            color: AppColors.white.withValues(alpha: 0.18),
                          ),
                        ),

                        // 4 stat chips in a row
                        Expanded(
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              _StatChip(
                                icon: Icons.check_circle_rounded,
                                value: widget.forwardedCount,
                                label: widget.isAmharic ? 'ተላልፏ' : 'Fwd',
                                iconColor: AppColors.white,
                              ),
                              _StatChip(
                                icon: Icons.hourglass_top_rounded,
                                value: widget.pendingCount,
                                label: widget.isAmharic ? 'ይጠበቃል' : 'Wait',
                                iconColor: AppColors.pending,
                              ),
                              _StatChip(
                                icon: Icons.close_rounded,
                                value: widget.failedCount,
                                label: widget.isAmharic ? 'አልተላለፈም' : 'Failed',
                                iconColor: AppColors.error,
                              ),
                              _StatChip(
                                icon: Icons.people_alt_rounded,
                                value: widget.activeEmployeesCount,
                                label: widget.isAmharic ? 'ሰራተኛ' : 'Staff',
                                iconColor: AppColors.white,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 12),

                  // ── Row 3: insight footer ────────────────────
                  GestureDetector(
                    onTap: widget.onInsightTap,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.white.withValues(alpha: 0.10),
                        borderRadius: const BorderRadius.only(
                          bottomLeft: Radius.circular(22),
                          bottomRight: Radius.circular(22),
                        ),
                      ),
                      child: Row(
                        children: [
                          // trend icon