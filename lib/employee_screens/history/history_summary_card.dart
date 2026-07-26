import 'package:flutter/material.dart';
import '../../core/core/app_colors.dart';
import 'transaction_model.dart';

class HistorySummaryCard extends StatelessWidget {
  final bool isAmharic;
  final List<TransactionModel> transactions;
  const HistorySummaryCard({
    super.key,
    required this.isAmharic,
    required this.transactions,
  });

  @override
  Widget build(BuildContext context) {
    final successful = transactions
        .where((t) => t.status == TransactionStatus.success)
        .toList();
    final totalAmount = successful.fold<double>(0, (sum, t) => sum + t.amount);
    final count = transactions.length;
    final avg = successful.isEmpty ? 0 : totalAmount / successful.length;
    final currency = isAmharic ? 'ብር' : 'ETB';

    final Map<Bank, double> byBank = {};
    for (final t in successful) {
      byBank[t.bank] = (byBank[t.bank] ?? 0) + t.amount;
    }

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: AppColors.black.withValues(alpha: 0.05),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            isAmharic ? 'ጠቅላላ ገቢ' : 'Total Income',
            style: const TextStyle(fontSize: 13, color: AppColors.greyDark),
          ),
          const SizedBox(height: 4),
          Text(
            '${totalAmount.toStringAsFixed(0)} $currency',
            style: const TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.w700,
              color: AppColors.blue,
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _StatItem(
                  label: isAmharic ? 'የክፍያ ብዛት' : 'Total Payments',
                  value: '$count',
                ),
              ),
              Container(width: 1, height: 32, color: AppColors.greyLight),
              Expanded(
                child: _StatItem(
                  label: isAmharic ? 'አማካይ መጠን' : 'Average Amount',
                  value: '${avg.toStringAsFixed(0)} $currency',
                ),
              ),
            ],
          ),
          if (byBank.isNotEmpty) ...[
            const SizedBox(height: 16),
            const Divider(height: 1, color: AppColors.greyLight),
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: byBank.entries
                  .map(
                    (e) => _BankChip(
                      bank: e.key,
                      amount: e.value,
                      currency: currency,
                    ),
                  )
                  .toList(),
            ),
          ],
        ],
      ),
    );
  }
}

class _StatItem extends StatelessWidget {
  final String label;
  final String value;
  const _StatItem({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 11, color: AppColors.greyMedium),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            color: AppColors.black,
          ),
        ),
      ],
    );
  }
}

class _BankChip extends StatelessWidget {
  final Bank bank;
  final double amount;
  final String currency;
  const _BankChip({
    required this.bank,
    required this.amount,
    required this.currency,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: bank.color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        '${bank.label}: ${amount.toStringAsFixed(0)} $currency',
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w600,
          color: bank.color,
        ),
      ),
    );
  }
}
