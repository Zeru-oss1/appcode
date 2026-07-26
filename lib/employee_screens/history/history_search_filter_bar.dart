import 'package:flutter/material.dart';
import '../../core/core/app_colors.dart';
import 'transaction_model.dart';

class HistorySearchBar extends StatelessWidget {
  final bool isAmharic;
  final ValueChanged<String> onChanged;
  const HistorySearchBar({
    super.key,
    required this.isAmharic,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.greyLight),
      ),
      child: TextField(
        onChanged: onChanged,
        style: const TextStyle(fontSize: 14, color: AppColors.black),
        decoration: InputDecoration(
          icon: const Padding(
            padding: EdgeInsets.only(left: 14),
            child: Icon(Icons.search, color: AppColors.greyMedium, size: 20),
          ),
          hintText: isAmharic
              ? 'በስም፣ በስልክ፣ በገንዘብ መጠን ወይም Ref ቁጥር ይፈልጉ...'
              : 'Search by name, phone, amount or Ref number...',
          hintStyle: const TextStyle(fontSize: 13, color: AppColors.greyMedium),
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(
            vertical: 14,
            horizontal: 8,
          ),
        ),
      ),
    );
  }
}

class HistoryFilterChips extends StatelessWidget {
  final bool isAmharic;
  final Bank? selectedBank;
  final TransactionStatus? selectedStatus;
  final ValueChanged<Bank?> onBankChanged;
  final ValueChanged<TransactionStatus?> onStatusChanged;

  const HistoryFilterChips({
    super.key,
    required this.isAmharic,
    required this.selectedBank,
    required this.selectedStatus,
    required this.onBankChanged,
    required this.onStatusChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.greyBackground,
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _BankChipRow(
            isAmharic: isAmharic,
            selected: selectedBank,
            onSelected: onBankChanged,
          ),
          const SizedBox(height: 6),
          _StatusChipRow(
            isAmharic: isAmharic,
            selected: selectedStatus,
            onSelected: onStatusChanged,
          ),
        ],
      ),
    );
  }
}

class _BankChipRow extends StatelessWidget {
  final bool isAmharic;
  final Bank? selected;
  final ValueChanged<Bank?> onSelected;
  const _BankChipRow({
    required this.isAmharic,
    required this.selected,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    final options = <Bank?>[null, ...Bank.values];
    return SizedBox(
      height: 34,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: options.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final bank = options[index];
          final label = bank == null ? (isAmharic ? 'ሁሉም' : 'All') : bank.label;
          return _Chip(
            label: label,
            isSelected: bank == selected,
            onTap: () => onSelected(bank),
          );
        },
      ),
    );
  }
}

class _StatusChipRow extends StatelessWidget {
  final bool isAmharic;
  final TransactionStatus? selected;
  final ValueChanged<TransactionStatus?> onSelected;
  const _StatusChipRow({
    required this.isAmharic,
    required this.selected,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    final options = <TransactionStatus?>[null, ...TransactionStatus.values];
    return SizedBox(
      height: 34,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: options.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final status = options[index];
          final label = status == null
              ? (isAmharic ? 'ሁሉም' : 'All')
              : '${status.emoji} ${status.label(isAmharic)}';
          return _Chip(
            label: label,
            isSelected: status == selected,
            onTap: () => onSelected(status),
          );
        },
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  final String label;
  final bool isSelected;
  final VoidCallback onTap;
  const _Chip({
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: isSelected ? AppColors.blue : AppColors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected ? AppColors.blue : AppColors.greyLight,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: isSelected ? AppColors.white : AppColors.greyDark,
          ),
        ),
      ),
    );
  }
}

class HistoryFilterHeaderDelegate extends SliverPersistentHeaderDelegate {
  final Widget child;
  final double height;
  HistoryFilterHeaderDelegate({required this.child, this.height = 82});

  @override
  double get minExtent => height;
  @override
  double get maxExtent => height;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    return Material(color: AppColors.greyBackground, child: child);
  }

  @override
  bool shouldRebuild(covariant HistoryFilterHeaderDelegate oldDelegate) => true;
}
