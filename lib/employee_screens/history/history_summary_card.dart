import 'package:flutter/material.dart';
import '../../core/core/app_colors.dart';
import '../employee_main_screen/offer_dialog.dart' show formatBirr;
import 'transaction_model.dart';

class HistorySummaryCard extends StatefulWidget {
  final bool isAmharic;
  final List<TransactionModel> transactions;

  const HistorySummaryCard({
    super.key,
    required this.isAmharic,
    required this.transactions,
  });

  @override
  State<HistorySummaryCard> createState() => _HistorySummaryCardState();
}

class _HistorySummaryCardState extends State<HistorySummaryCard> {
  bool _visible = true;

  @override
  Widget build(BuildContext context) {
    final successful = widget.transactions
        .where((t) => t.status == TransactionStatus.success)
        .toList();
    final total = successful.fold<double>(0, (s, t) => s + t.amount);
    final count = widget.transactions.length;

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [AppColors.blue, AppColors.blue.withValues(alpha: 0.82)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: AppColors.blue.withValues(alpha: 0.30),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Stack(
        children: [
          // decorative circles
          Positioned(top: -20, right: -20, child: _circle(80, 0.07)),
          Positioned(bottom: -16, right: 50, child: _circle(52, 0.05)),
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // label + eye
                Row(
                  children: [
                    Text(
                      widget.isAmharic ? 'ጠቅላላ ገቢ' : 'Total Income',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.white.withValues(alpha: 0.80),
                        fontWeight: FontWeight.w500,
                        letterSpacing: 0.3,
                      ),
                    ),
                    const Spacer(),
                    GestureDetector(
                      onTap: () => setState(() => _visible = !_visible),
                      child: Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: AppColors.white.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(
                          _visible
                              ? Icons.visibility_rounded
                              : Icons.visibility_off_rounded,
                          color: AppColors.white,
                          size: 16,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                // amount
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 220),
                  child: _visible
                      ? Text(
                          '${formatBirr((total * 100).round())} ${widget.isAmharic ? "ብር" : "ETB"}',
                          key: const ValueKey('show'),
                          style: const TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.w800,
                            color: AppColors.white,
                            letterSpacing: -0.5,
                          ),
                        )
                      : Text(
                          '••••• ${widget.isAmharic ? "ብር" : "ETB"}',
                          key: const ValueKey('hide'),
                          style: const TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.w800,
                            color: AppColors.white,
                            letterSpacing: 3,
                          ),
                        ),
                ),
                const SizedBox(height: 14),
                // divider
                Container(
                  height: 1,
                  color: AppColors.white.withValues(alpha: 0.18),
                ),
                const SizedBox(height: 12),
                // count row
                Row(
                  children: [
                    const Icon(
                      Icons.receipt_rounded,
                      color: AppColors.white,
                      size: 14,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      widget.isAmharic ? '$count ክፍያዎች' : '$count Payments',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.white.withValues(alpha: 0.85),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.white.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        widget.isAmharic
                            ? '${successful.length} ተሳክቷል'
                            : '${successful.length} Success',
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: AppColors.white,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _circle(double size, double opacity) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: AppColors.white.withValues(alpha: opacity),
      ),
    );
  }
}
