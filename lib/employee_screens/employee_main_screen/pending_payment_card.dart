import 'package:flutter/material.dart';

import '../../core/core/app_colors.dart';
import 'offer_dialog.dart';
import 'pending_payment.dart';
import 'payment_input_section.dart';

/// PayBirr - Pending Queue Card (Horizontal Scroll ውስጥ የሚታይ)
class PendingPaymentCard extends StatelessWidget {
  final PendingPayment payment;

  /// O59: server-frame "now" from the screen's RequestClock.
  final DateTime now;
  final bool isAmharic;
  final VoidCallback onCancel;
  final VoidCallback? onExtendWait;

  /// ⚠️ DEMO/TEST ONLY — Firebase ሲገናኝ ማስወገድ ተገቢ ነው
  final VoidCallback? onDemoConfirm;

  /// Task 6 B2-2: an offer for this request (R7).
  final OfferCardHint offerHint;
  final VoidCallback? onOffer;

  const PendingPaymentCard({
    super.key,
    required this.payment,
    required this.now,
    required this.isAmharic,
    required this.onCancel,
    this.onExtendWait,
    this.onDemoConfirm,
    this.offerHint = OfferCardHint.none,
    this.onOffer,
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
      bgColor = AppColors.blue.withValues(alpha: 0.06);
      borderColor = AppColors.blue.withValues(alpha: 0.35);
      accentColor = AppColors.blue;
    } else if (isExpired) {
      bgColor = AppColors.error.withValues(alpha: 0.05);
      borderColor = AppColors.error.withValues(alpha: 0.3);
      accentColor = AppColors.error;
    } else {
      bgColor = AppColors.white;
      borderColor = AppColors.blue.withValues(alpha: 0.25);
      accentColor = AppColors.blue;
    }

    final card = AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOut,
      width: 168,
      margin: const EdgeInsets.only(right: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: borderColor, width: 1.2),
        boxShadow: [
          BoxShadow(
            color: AppColors.black.withValues(alpha: 0.04),
            blurRadius: 8,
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
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: accentColor.withValues(alpha: 0.25),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 5,
                      height: 5,
                      decoration: BoxDecoration(
                        color: accentColor,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'Queue #${payment.queueNumber.toString().padLeft(2, '0')}',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: accentColor,
                      ),
                    ),
                  ],
                ),
              ),
              GestureDetector(
                onTap: onCancel,
                child: const Icon(
                  Icons.close_rounded,
                  size: 18,
                  color: AppColors.greyMedium,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            '${payment.amount.toStringAsFixed(0)} ${isAmharic ? "ብር" : "ETB"}'
            '${payment.bank.isEmpty ? '' : ' · ${PaymentInputSection.bankLabel(payment.bank, isAmharic)}'}',
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: AppColors.black,
              letterSpacing: -0.3,
            ),
          ),
          if (payment.note.trim().isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              payment.note,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.greyDark,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
          const SizedBox(height: 10),
          if (isConfirmed)
            Row(
              children: [
                Icon(Icons.check_circle_rounded, size: 16, color: accentColor),
                const SizedBox(width: 4),
                Text(
                  isAmharic ? 'ተረጋግጧል' : 'Confirmed',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: accentColor,
                  ),
                ),
              ],
            )
          else if (isExpired)
            Row(
              children: [
                Icon(
                  Icons.hourglass_disabled_rounded,
                  size: 16,
                  color: accentColor,
                ),
                const SizedBox(width: 4),
                Text(
                  isAmharic ? 'ጊዜው አልፏል' : 'Time expired',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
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
                  _formatTimer(payment.remainingAt(now)),
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: accentColor,
                  ),
                ),
                const Spacer(),
                _buildExtendButton(accentColor),
              ],
            ),
          if (!isConfirmed && !isExpired && offerHint != OfferCardHint.none) ...[
            const SizedBox(height: 8),
            _buildOfferButton(),
          ],
        ],
      ),
    );

    if (onDemoConfirm == null || isConfirmed) return card;
    return GestureDetector(onLongPress: onDemoConfirm, child: card);
  }

  /// Open → verify the payment; owner review / possible overflow → call owner.
  Widget _buildOfferButton() {
    final open = offerHint == OfferCardHint.open;
    final color = open ? AppColors.blue : Colors.orange;
    return GestureDetector(
      key: ValueKey('offer_${payment.id}'),
      onTap: onOffer,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
        decoration: BoxDecoration(
          color: open ? color : color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: color.withValues(alpha: 0.5)),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            open
                ? (isAmharic ? '💰 ክፍያ ደርሷል · ያረጋግጡ' : '💰 Payment in · verify')
                : (isAmharic ? '📞 ለባለቤቱ ይደውሉ' : '📞 Call the owner'),
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w800,
              color: open ? AppColors.white : color,
            ),
          ),
        ),
      ),
    );
  }

  /// "+5" — server-counted; disabled after 2 extensions (15-minute cap).
  Widget _buildExtendButton(Color accentColor) {
    final enabled = onExtendWait != null && payment.canExtend;
    final color = enabled ? accentColor : AppColors.greyMedium;
    return GestureDetector(
      key: ValueKey('extend_wait_${payment.id}'),
      onTap: enabled ? onExtendWait : null,
      child: Opacity(
        opacity: enabled ? 1.0 : 0.4,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: color.withValues(alpha: 0.35)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.add_rounded, size: 13, color: color),
              Text(
                isAmharic ? '5 ደቂቃ' : '5 min',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
