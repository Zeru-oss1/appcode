import 'package:flutter/material.dart';
import '../../../core/core/app_colors.dart';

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
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  // ── Ethiopian calendar ───────────────────────────────────────
  String _getFormattedDate() {
    final g = DateTime.now();
    final etMonthsAm = [
      'መስከረም',
      'ጥቅምት',
      'ህዳር',
      'ታህሳስ',
      'ጥር',
      'የካቲት',
      'መጋቢት',
      'ሚያዚያ',
      'ግንቦት',
      'ሰኔ',
      'ሐምሌ',
      'ነሐሴ',
      'ጳጉሜ',
    ];
    final etMonthsEn = [
      'Meskerm',
      'Tikimt',
      'Hidar',
      'Tahsas',
      'Tir',
      'Yekatit',
      'Megabit',
      'Miazia',
      'Ginbot',
      'Sene',
      'Hamle',
      'Nehase',
      'Pagume',
    ];
    final jdn = _toJDN(g.year, g.month, g.day);
    final etDate = _jdnToEthiopian(jdn);
    final mIdx = (etDate[1] - 1).clamp(0, 12);
    return widget.isAmharic
        ? '${etMonthsAm[mIdx]} ${etDate[2]}'
        : '${etMonthsEn[mIdx]} ${etDate[2]}';
  }

  int _toJDN(int y, int m, int d) {
    final a = (14 - m) ~/ 12;
    final yr = y + 4800 - a;
    final mo = m + 12 * a - 3;
    return d +
        (153 * mo + 2) ~/ 5 +
        365 * yr +
        yr ~/ 4 -
        yr ~/ 100 +
        yr ~/ 400 -
        32045;
  }

  List<int> _jdnToEthiopian(int jdn) {
    final r = (jdn - 1723856) % 1461;
    final n = r % 365 + 365 * (r ~/ 1460);
    final year = 4 * ((jdn - 1723856) ~/ 1461) + r ~/ 365 - r ~/ 1460;
    final month = n ~/ 30 + 1;
    final day = n % 30 + 1;
    return [year, month, day];
  }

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
                          Container(
                            width: 22,
                            height: 22,
                            decoration: BoxDecoration(
                              color: AppColors.white.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            alignment: Alignment.center,
                            child: Icon(
                              isUp
                                  ? Icons.trending_up_rounded
                                  : Icons.trending_down_rounded,
                              size: 13,
                              color: AppColors.white,
                            ),
                          ),
                          const SizedBox(width: 8),

                          // percent label
                          RichText(
                            text: TextSpan(
                              children: [
                                TextSpan(
                                  text: '${isUp ? '+' : '-'}$pct%  ',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.white,
                                  ),
                                ),
                                TextSpan(
                                  text: widget.isAmharic
                                      ? 'ከትናንት ጋር ሲነጻጸር'
                                      : 'vs yesterday',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: AppColors.white.withValues(
                                      alpha: 0.60,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),

                          const Spacer(),

                          // Sparkline — white
                          _Sparkline(animated: _ctrl),

                          const SizedBox(width: 4),
                          Icon(
                            Icons.chevron_right_rounded,
                            size: 14,
                            color: AppColors.white.withValues(alpha: 0.40),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _StatChip — compact icon + number + label
// ─────────────────────────────────────────────────────────────────────────────
class _StatChip extends StatelessWidget {
  final IconData icon;
  final int value;
  final String label;
  final Color iconColor;

  const _StatChip({
    required this.icon,
    required this.value,
    required this.label,
    required this.iconColor,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: iconColor),
        const SizedBox(height: 3),
        TweenAnimationBuilder<int>(
          tween: IntTween(begin: 0, end: value),
          duration: const Duration(milliseconds: 800),
          curve: Curves.easeOutCubic,
          builder: (_, v, __) => Text(
            v.toString(),
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: AppColors.white,
              height: 1.0,
            ),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: TextStyle(
            fontSize: 9,
            fontWeight: FontWeight.w500,
            color: AppColors.white.withValues(alpha: 0.60),
            letterSpacing: 0.1,
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _Sparkline — lightweight line-style graph (no external package)
// ─────────────────────────────────────────────────────────────────────────────
class _Sparkline extends StatelessWidget {
  final Animation<double> animated;

  const _Sparkline({required this.animated});

  static const _points = [0.45, 0.38, 0.60, 0.50, 0.70, 0.62, 1.0];

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: animated,
      builder: (_, __) => CustomPaint(
        size: const Size(52, 22),
        painter: _SparklinePainter(
          points: _points,
          color: AppColors.white,
          progress: animated.value,
        ),
      ),
    );
  }
}

class _SparklinePainter extends CustomPainter {
  final List<double> points;
  final Color color;
  final double progress;

  _SparklinePainter({
    required this.points,
    required this.color,
    required this.progress,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty) return;

    final paint = Paint()
      ..color = color.withValues(alpha: 0.90)
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;

    final fillPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [color.withValues(alpha: 0.25), color.withValues(alpha: 0.0)],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height))
      ..style = PaintingStyle.fill;

    final path = Path();
    final fillPath = Path();
    final step = size.width / (points.length - 1);

    Offset? prev;
    for (int i = 0; i < points.length; i++) {
      final x = i * step;
      final y = size.height - (points[i] * size.height * 0.85 + 1);
      final pt = Offset(x, y);

      if (i == 0) {
        path.moveTo(pt.dx, pt.dy);
        fillPath.moveTo(pt.dx, size.height);
        fillPath.lineTo(pt.dx, pt.dy);
      } else {
        // smooth bezier
        final cp1 = Offset(prev!.dx + step * 0.5, prev.dy);
        final cp2 = Offset(pt.dx - step * 0.5, pt.dy);
        path.cubicTo(cp1.dx, cp1.dy, cp2.dx, cp2.dy, pt.dx, pt.dy);
        fillPath.cubicTo(cp1.dx, cp1.dy, cp2.dx, cp2.dy, pt.dx, pt.dy);
      }
      prev = pt;

      // stop at animation progress
      if (i / (points.length - 1) >= progress) break;
    }

    fillPath.lineTo(prev!.dx, size.height);
    fillPath.close();

    canvas.drawPath(fillPath, fillPaint);
    canvas.drawPath(path, paint);

    // dot at last visible point
    canvas.drawCircle(prev, 2.5, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_SparklinePainter old) =>
      old.progress != progress || old.color != color;
}
