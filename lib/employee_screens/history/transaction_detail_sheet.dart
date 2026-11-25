import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import '../../core/core/app_colors.dart';
import '../employee_main_screen/offer_dialog.dart' show formatBirr;
import 'transaction_model.dart';

class TransactionDetailSheet extends StatelessWidget {
  final TransactionModel transaction;
  final bool isAmharic;
  const TransactionDetailSheet({
    super.key,
    required this.transaction,
    required this.isAmharic,
  });

  static void show(
    BuildContext context,
    TransactionModel transaction,
    bool isAmharic, {
    Listenable? changes,
    TransactionModel? Function()? current,
  }) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) {
        Widget detail() {
          final row = current == null ? transaction : current();
          return row == null ? const SizedBox.shrink()
              : TransactionDetailSheet(transaction: row, isAmharic: isAmharic);
        }
        return changes == null ? detail()
            : ListenableBuilder(listenable: changes, builder: (_, _) => detail());
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final isSuccess = transaction.status == TransactionStatus.success;
    final isAwash = transaction.bank == Bank.awash;
    // O95 (owner 2026-11-20): BOA prints no payer account either — its receipt
    // number takes the account place (Telebirr / CBE unchanged).
    final isBoa = transaction.bank == Bank.boa || transaction.bank == Bank.abyssinia;
    final hasRef = transaction.refNumber.trim().isNotEmpty &&
        transaction.refNumber.trim() != '—';
    return Container(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      decoration: const BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SafeArea(
        top: false,
        // Long names / references (O85) on a small screen or large font scroll.
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.greyLight,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              const SizedBox(height: 20),
              Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  color: (isSuccess ? AppColors.blue : transaction.status.color)
                      .withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  isSuccess
                      ? Icons.check_circle
                      : (transaction.status == TransactionStatus.failed
                            ? Icons.cancel
                            : Icons.access_time_filled),
                  color: isSuccess ? AppColors.blue : transaction.status.color,
                  size: 34,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                '${formatBirr(transaction.amountMinor)} ${isAmharic ? 'ብር' : 'ETB'}',
                style: const TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w700,
                  color: AppColors.black,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                transaction.status.label(isAmharic),
                style: TextStyle(
                  fontSize: 13,
                  color: transaction.status.color,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 20),
              const Divider(color: AppColors.greyLight),
              _DetailRow(
                label: transaction.status == TransactionStatus.failed
                    ? (isAmharic ? 'ጥያቄ' : 'Request')
                    : (isAmharic ? 'ከ (ላኪ)' : 'From (Sender)'),
                value: transaction.senderName,
              ),
              // O95 (owner 2026-11-20): Awash keeps its Txn ID like a masked account
              // ("****1937", from the receipt after the claim) — labelled "Txn ID".
              // BOA prints no payer account: its receipt number takes that place.
              if (isAwash && transaction.senderPhone.trim().isNotEmpty)
                _DetailRow(label: 'Txn ID', value: transaction.senderPhone),
              if (isBoa && hasRef) _referenceRow(context),
              // Never a made-up number: shown only when there is a real one
              // (masked, from the receipt after the claim — O85).
              if (!isAwash && !isBoa && transaction.senderPhone.trim().isNotEmpty)
                _DetailRow(
                  label: isAmharic ? 'የከፋይ ስልክ/አካውንት' : 'Payer phone/account',
                  value: transaction.senderPhone,
                ),
              _DetailRow(
                label: isAmharic ? 'ባንክ' : 'Bank',
                value: transaction.bank.label,
              ),
              _DetailRow(
                label: isAmharic ? 'ቀን' : 'Date',
                value: DateFormat('MMM dd, yyyy').format(transaction.dateTime),
              ),
              if (transaction.paidAt != null)
                _DetailRow(
                  label: isAmharic ? 'የተከፈለበት ሰዓት' : 'Paid at',
                  value: DateFormat('hh:mm a').format(transaction.paidAt!.toLocal()),
                ),
              _DetailRow(
                label: transaction.paidAt != null
                    ? (isAmharic ? 'የተረጋገጠበት ሰዓት' : 'Confirmed at')
                    : (isAmharic ? 'ሰዓት' : 'Time'),
                value: DateFormat('hh:mm a').format(transaction.dateTime),
              ),
              if (!isBoa && hasRef) _referenceRow(context),
              _DetailRow(
                label: isAmharic ? 'ገንዘቡን የተቀበለው' : 'Received By',
                value: transaction.cashierName,
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: () => Navigator.pop(context),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    side: const BorderSide(color: AppColors.greyLight),
                  ),
                  child: Text(
                    isAmharic ? 'ዝጋ' : 'Close',
                    style: const TextStyle(
                      color: AppColors.black,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _referenceRow(BuildContext context) {
    return _DetailRow(
      // Owner 2026-11-03 (O85): the full reference after the claim;
      // "…XXXX" (last 4) from an older owner app.
      label: transaction.refNumber.startsWith('…')
          ? (isAmharic ? 'ደረሰኝ (መጨረሻ 4)' : 'Reference (last 4)')
          : (isAmharic ? 'የደረሰኝ ቁጥር' : 'Reference'),
      value: transaction.refNumber,
      trailing: IconButton(
        icon: const Icon(Icons.copy, size: 18, color: AppColors.blue),
        onPressed: () {
          Clipboard.setData(ClipboardData(text: transaction.refNumber));
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(isAmharic ? 'ተቀድቷል' : 'Copied'),
              duration: const Duration(seconds: 1),
            ),
          );
        },
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  final String label;
  final String value;
  final Widget? trailing;
  const _DetailRow({required this.label, required this.value, this.trailing});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(fontSize: 13, color: AppColors.greyMedium),
            ),
          ),
          // Long names / references wrap instead of overflowing the row.
          Flexible(
            flex: 2,
            child: Text(
            value,
            textAlign: TextAlign.end,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: AppColors.black,
            ),
            ),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}
