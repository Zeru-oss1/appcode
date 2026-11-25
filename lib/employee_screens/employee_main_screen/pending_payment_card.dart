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

  /// Task 6 B2-2: an offer for this request (R7).
  final OfferCardHint offerHint;
  final VoidCallback? onOffer;

  /// §7n: time left to verify an arrived payment (shown once the request's
  /// own time is over); null = nothing to verify.
  final Duration? verifyLeft;

  /// +5 is still accepted by the server (before expiry + grace).
  final bool canExtendNow;

  /// A +5 is being sent: the button shows a spinner and cannot be tapped again.
  final bool extending;

  const PendingPaymentCard({
    super.key,
    required this.payment,
    required this.now,
    required this.isAmharic,
    required this.onCancel,
    this.onExtendWait,
    this.offerHint = OfferCardHint.none,
    this.onOffer,
    this.verifyLeft,
    this.canExtendNow = false,
    this.extending = false,
  });

  String _formatTimer(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    // §7n: a payment waiting for verification wins over "time over" — one
    // truth: never "time over" and "tap to verify" on the same card.
    final verifying = offerHint == OfferCardHint.open && !payment.verificationFailed &&
        payment.status != PendingPaymentStatus.confirmed;
    final isExpired = payment.isTimeUp && !verifying;
    final isConfirmed = payment.status == PendingPaymentStatus.confirmed;
    // Owner 2026-10-29: stopped — no timer, no +5; only "call owner".
    final isFailed = payment.verificationFailed && !isConfirmed;
    // Owner 2026-10-30: cancel not on the server yet (offline).
    final isCancelling = (payment.cancelPendingOffline || payment.cancelRequested) &&
        !isConfirmed &&
        !isFailed;

    Color bgColor;
    Color borderColor;
    Color accentColor;

    if (isConfirmed) {
      bgColor = AppColors.blue.withValues(alpha: 0.06);
      borderColor = AppColors.blue.withValues(alpha: 0.35);
      accentColor = AppColors.blue;
    } else if (isCancelling) {
      bgColor = AppColors.greyLight.withValues(alpha: 0.35);
      borderColor = AppColors.greyMedium.withValues(alpha: 0.5);
      accentColor = AppColors.greyDark;
    } else if (isExpired || isFailed) {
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
      width: 158,
      margin: const EdgeInsets.only(right: 10),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor, width: 1.15),
        boxShadow: [
          BoxShadow(
            color: accentColor.withValues(alpha: 0.07),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
          BoxShadow(
            color: AppColors.black.withValues(alpha: 0.03),
            blurRadius: 4,
            offset: const Offset(0, 1),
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
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: 0.11),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: accentColor.withValues(alpha: 0.22),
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
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                        color: accentColor,
                      ),
                    ),
                  ],
                ),
              ),
              if (!isCancelling)
                GestureDetector(
                  onTap: onCancel,
                  behavior: HitTestBehavior.opaque,
                  child: Container(
                    width: 22,
                    height: 22,
                    decoration: const BoxDecoration(
                      color: AppColors.greyBackground,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.close_rounded,
                      size: 14,
                      color: AppColors.greyDark,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 7),
          SizedBox(
            width: double.infinity,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                '${formatBirr(payment.amountMinor)} ${isAmharic ? "ብር" : "ETB"}',
                maxLines: 1,
                style: const TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w800,
                  color: AppColors.black,
                  letterSpacing: -0.3,
                  height: 1.15,
                ),
              ),
            ),
          ),
          if (payment.bank.isNotEmpty) ...[
            const SizedBox(height: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: AppColors.greyBackground,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: AppColors.greyLight),
              ),
              child: Text(
                PaymentInputSection.bankLabel(payment.bank, isAmharic),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: AppColors.greyDark,
                ),
              ),
            ),
          ],
          if (payment.note.trim().isNotEmpty) ...[
            const SizedBox(height: 5),
            Text(
              payment.note.trim(),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11,
                color: AppColors.greyDark,
                fontWeight: FontWeight.w500,
                height: 1.25,
              ),
            ),
          ],
          // Status + offer button sit at the bottom of the uniform-height card.
          const Spacer(),
          if (isConfirmed)
            Row(
              children: [
                Icon(Icons.check_circle_rounded, size: 15, color: accentColor),
                const SizedBox(width: 4),
                Text(
                  isAmharic ? 'ተረጋግጧል' : 'Confirmed',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: accentColor,
                  ),
                ),
              ],
            )
          else if (isCancelling)
            Row(
              children: [
                const SizedBox(
                  width: 11,
                  height: 11,
                  child: CircularProgressIndicator(strokeWidth: 1.7),
                ),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    payment.cancelPendingOffline
                        ? (isAmharic ? '⏳ በመሰረዝ ላይ · ኢንተርኔት ያረጋግጡ' : '⏳ Cancelling · check internet')
                        : (isAmharic ? '⏳ በመሰረዝ ላይ…' : '⏳ Cancelling…'),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: accentColor,
                      height: 1.2,
                    ),
                  ),
                ),
              ],
            )
          else if (isFailed)
            Text(
              _failText(),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
                color: AppColors.error,
                height: 1.2,
              ),
            )
          else if (isExpired)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.hourglass_disabled_rounded,
                  size: 14,
                  color: accentColor,
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    isAmharic
                        ? '⚠️ ጊዜው አልፏል፤ ክፍያው አልተረጋገጠም'
                        : '⚠️ Time is over; payment not verified',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: accentColor,
                      height: 1.2,
                    ),
                  ),
                ),
              ],
            )
          else
            Row(
              children: [
                Icon(Icons.timer_outlined, size: 14, color: accentColor),
                const SizedBox(width: 3),
                Expanded(
                  child: Text(
                    verifyLeft != null && !now.isBefore(payment.expiresAt)
                        ? '${isAmharic ? 'ለማረጋገጥ' : 'Verify'} ${_formatTimer(verifyLeft!)}'
                        : _formatTimer(payment.remainingAt(now)),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: accentColor,
                    ),
                  ),
                ),
                if (canExtendNow) _buildExtendButton(accentColor),
              ],
            ),
          if (isFailed) ...[
            const SizedBox(height: 6),
            _buildCallOwnerButton(AppColors.error),
          ] else if (!isConfirmed && !isCancelling && offerHint != OfferCardHint.none) ...[
            // A payment made in time may still arrive during the grace: verify it.
            const SizedBox(height: 6),
            _buildOfferButton(),
          ] else if (isExpired && !isConfirmed && !isCancelling) ...[
            const SizedBox(height: 6),
            _buildCallOwnerButton(AppColors.error),
          ],
        ],
      ),
    );

    return card;
  }

  /// Open → verify the payment; owner review / possible overflow → call owner.
  /// Owner 2026-10-28: never "payment arrived" before the 4 digits / name
  /// check — "unverified · tap to verify", unlike the blue "confirmed".
  Widget _buildOfferButton() {
    final open = offerHint == OfferCardHint.open;
    if (!open) {
      return _buildCallOwnerButton(
        Colors.orange,
        label: offerHint == OfferCardHint.callOwner
            ? (isAmharic ? '📋 ብዙ ክፍያዎች · ለባለቤቱ ይደውሉ' : '📋 Many payments · Call owner')
            : (isAmharic ? '👁 ባለቤቱ ይመርምር · ይደውሉ' : '👁 Owner must check · Call'),
      );
    }
    final color = Colors.orange.shade800;
    return GestureDetector(
      key: ValueKey('offer_${payment.id}'),
      onTap: onOffer,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 7),
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: color.withValues(alpha: 0.5)),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            isAmharic ? '🔒 ያልተረጋገጠ · ለማረጋገጥ ይጫኑ' : '🔒 Unverified · Tap to verify',
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: AppColors.white,
            ),
          ),
        ),
      ),
    );
  }

  String _failText() {
    switch (payment.failReason) {
      case VerificationFailReason.locked:
        return isAmharic ? '🔒 የቁጥር ማረጋገጫ ተቆልፏል' : '🔒 Code check locked';
      case VerificationFailReason.ownerReview:
        return isAmharic ? '👁 ባለቤቱ ይመርምር' : '👁 Owner must check';
      case VerificationFailReason.triesUsed:
        return isAmharic ? '⚠️ ማረጋገጥ አልተቻለም' : '⚠️ Verification failed';
    }
  }

  Widget _buildCallOwnerButton(Color color, {String? label}) {
    return GestureDetector(
      key: ValueKey('call_owner_${payment.id}'),
      onTap: onOffer,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 7),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: color.withValues(alpha: 0.5)),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            label ?? (isAmharic ? '📞 ለባለቤቱ ይደውሉ' : '📞 Call the owner'),
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
        ),
      ),
    );
  }

  /// "+5" — server-counted; disabled after 2 extensions (15-minute cap).
  Widget _buildExtendButton(Color accentColor) {
    final enabled = onExtendWait != null && payment.canExtend && canExtendNow;
    final color = enabled ? accentColor : AppColors.greyMedium;
    return GestureDetector(
      key: ValueKey('extend_wait_${payment.id}'),
      onTap: enabled && !extending ? onExtendWait : null,
      child: Opacity(
        opacity: enabled ? 1.0 : 0.4,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: color.withValues(alpha: 0.35)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (extending)
                Padding(
                  padding: const EdgeInsets.only(right: 3),
                  child: SizedBox(
                    key: ValueKey('extend_wait_busy_${payment.id}'),
                    width: 10,
                    height: 10,
                    child: CircularProgressIndicator(strokeWidth: 1.6, color: color),
                  ),
                )
              else
                Icon(Icons.add_rounded, size: 12, color: color),
              Text(
                isAmharic ? '5 ደቂቃ' : '5 min',
                style: TextStyle(
                  fontSize: 10.5,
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
