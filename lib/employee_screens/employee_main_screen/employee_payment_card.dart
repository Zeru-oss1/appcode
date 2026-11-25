import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../core/core/app_colors.dart';
import '../history/transaction_model.dart';
import 'offer_dialog.dart' show formatBirr;

/// Matches the owner's payment card timestamp style (ጠዋት/ከሰዓት in Amharic).
String formatEmployeeCardTime(DateTime dt, {required bool isAmharic}) {
  final local = dt.toLocal();
  if (!isAmharic) return DateFormat('hh:mm a').format(local);
  final h = local.hour;
  final m = local.minute.toString().padLeft(2, '0');
  final period = h < 12 ? 'ጠዋት' : 'ከሰዓት';
  final hour12 = h == 0 ? 12 : (h > 12 ? h - 12 : h);
  return '$hour12:$m $period';
}

/// PayBirr - Employee Payment Card (outer design matches owner MessageCard).
class EmployeePaymentCard extends StatelessWidget {
  final String senderName;
  final String refNumber;
  final double amount;
  final int? amountMinor;
  final String time;
  final String bankType;
  final bool isAmharic;
  final TransactionStatus status;
  final VoidCallback? onTap;
  final double horizontalMargin;

  const EmployeePaymentCard({
    super.key,
    required this.senderName,
    required this.refNumber,
    required this.amount,
    this.amountMinor,
    required this.time,
    required this.bankType,
    required this.isAmharic,
    this.status = TransactionStatus.success,
    this.onTap,
    this.horizontalMargin = 0,
  });

  int get _effectiveAmountMinor => amountMinor ?? (amount * 100).round();

  String _statusText() {
    switch (status) {
      case TransactionStatus.success:
        return isAmharic ? '✅ ተረጋግጧል' : '✅ Confirmed';
      case TransactionStatus.expired:
        return isAmharic ? '⏳ በመጠባበቅ' : '⏳ Pending';
      case TransactionStatus.failed:
        return isAmharic ? 'ጊዜው ያለፈበት' : 'Expired';
    }
  }

  Color _statusFg() {
    switch (status) {
      case TransactionStatus.success:
        return AppColors.blue.withValues(alpha: 0.78);
      case TransactionStatus.expired:
        return AppColors.pending.withValues(alpha: 0.9);
      case TransactionStatus.failed:
        return AppColors.error.withValues(alpha: 0.85);
    }
  }

  Color _statusBg() {
    switch (status) {
      case TransactionStatus.success:
        return AppColors.blue.withValues(alpha: 0.06);
      case TransactionStatus.expired:
        return AppColors.pending.withValues(alpha: 0.08);
      case TransactionStatus.failed:
        return AppColors.error.withValues(alpha: 0.08);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bankLabel = employeeBankBadgeLabel(bankFromTag(bankType));

    return Padding(
      padding: EdgeInsets.symmetric(horizontal: horizontalMargin, vertical: 5),
      child: Material(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              color: AppColors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.greyLight),
              boxShadow: [
                BoxShadow(
                  color: AppColors.black.withValues(alpha: 0.04),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        senderName,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14.5,
                          color: AppColors.black,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: _statusBg(),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            _statusText(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w500,
                              color: _statusFg(),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '${formatBirr(_effectiveAmountMinor)} ${isAmharic ? 'ብር' : 'ETB'}',
                      style: const TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.bold,
                        color: AppColors.black,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      time,
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.greyMedium,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.greyBackground,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: AppColors.greyLight),
                      ),
                      child: Text(
                        bankLabel,
                        style: const TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.bold,
                          color: AppColors.greyDark,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
