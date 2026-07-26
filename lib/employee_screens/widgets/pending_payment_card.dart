import 'package:flutter/material.dart';
import '../models/pending_payment.dart';

/// PayBirr - Pending Queue Card (Horizontal Scroll ውስጥ የሚታይ)
class PendingPaymentCard extends StatelessWidget {
  final PendingPayment payment;
  final bool isAmharic;
  final VoidCallback onCancel;

  /// ⚠️ DEMO/TEST ONLY — Firebase ሲገናኝ ማስወገድ ተገቢ ነው
  final VoidCallback? onDemoConfirm;

  const PendingPaymentCard({
    super.key,
    required this.payment,
    required this.isAmharic,
    required this.onCancel,
    this.onDemoConfirm,
  });

  String _formatTimer(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final isExpired = payment.status == PendingPaymentStatus.expired;
    final isConfirmed = payment.status == PendingPaymentStatus.confirmed;

    Color bgColor;
    Color borderColor;
    Color accentColor;

    if (isConfirmed) {
      bgColor = Colors.green.shade50;
      borderColor = Colors.green.shade300;
      accentColor = Colors.green.shade700;
    } else if (isExpired) {
      bgColor = Colors.red.shade50;
      borderColor = Colors.red.shade300;
      accentColor = Colors.red.shade700;
    } else {
      bgColor = Colors.white;
      borderColor = const Color(0xFF0052CC).withValues(alpha: 0.25);
      accentColor = const Color(0xFF0052CC);
    }

    final card = AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOut,
      width: 168,
      margin: const EdgeInsets.only(right: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderColor, width: 1.2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  'Queue #${payment.queueNumber.toString().padLeft(2, '0')}',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: accentColor,
                  ),
                ),
              ),
              GestureDetector(
                onTap: onCancel,
                child: Icon(
                  Icons.close_rounded,
                  size: 18,
                  color: Colors.grey.shade500,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            '${payment.amount.toStringAsFixed(2)} ብር',
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: Color(0xFF111827),
            ),
          ),
          if (payment.note.trim().isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              payment.note,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
            ),
          ],
          const SizedBox(height: 10),
          if (isConfirmed)
            Row(
              children: [
                Icon(Icons.check_circle, size: 16, color: accentColor),
                const SizedBox(width: 4),
                Text(
                  isAmharic ? '✅ ተረጋግጧል' : '✅ Confirmed',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: accentColor,
                  ),
                ),
              ],
            )
          else if (isExpired)
            Row(
              children: [
                Icon(Icons.hourglass_disabled, size: 16, color: accentColor),
                const SizedBox(width: 4),
                Text(
                  isAmharic ? '⌛ ጊዜው አልፏል' : '⌛ Time expired',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: accentColor,
                  ),
                ),
              ],
            )
          else
            Row(
              children: [
                Icon(Icons.timer_outlined, size: 16, color: accentColor),
                const SizedBox(width: 4),
                Text(
                  _formatTimer(payment.remaining),
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: accentColor,
                  ),
                ),
              ],
            ),
        ],
      ),
    );

    if (onDemoConfirm == null || isConfirmed) return card;
    return GestureDetector(onLongPress: onDemoConfirm, child: card);
  }
}
