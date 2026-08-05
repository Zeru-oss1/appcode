import 'package:flutter/material.dart';
import '../../core/core/app_colors.dart';
import 'transaction_model.dart';

// ─── Search Bar ───────────────────────────────────────────────────────────────

class HistorySearchBar extends StatefulWidget {
  final bool isAmharic;
  final ValueChanged<String> onChanged;

  const HistorySearchBar({
    super.key,
    required this.isAmharic,
    required this.onChanged,
  });

  @override
  State<HistorySearchBar> createState() => _HistorySearchBarState();
}

class _HistorySearchBarState extends State<HistorySearchBar> {
  final _controller = TextEditingController();
  bool _hasText = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      height: 48,
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(14),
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
        children: [
          const SizedBox(width: 14),
          const Icon(
            Icons.search_rounded,
            color: AppColors.greyMedium,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              controller: _controller,
              onChanged: (v) {
                setState(() => _hasText = v.isNotEmpty);
                widget.onChanged(v);
              },
              style: const TextStyle(
                fontSize: 13,
                color: AppColors.black,
                fontWeight: FontWeight.w500,
              ),
              decoration: InputDecoration(
                hintText: widget.isAmharic
                    ? 'በስም፣ በመጠን ወይም በስልክ ይፈልጉ'
                    : 'Search by name, amount or phone',
                hintStyle: const TextStyle(
                  fontSize: 12.5,
                  color: AppColors.greyMedium,
                  fontWeight: FontWeight.w400,
                ),
                border: InputBorder.none,
                isDense: true,
                contentPadding: EdgeInsets.zero,
              ),
            ),
          ),
          if (_hasText)
            GestureDetector(
              onTap: () {
                _controller.clear();
                setState(() => _hasText = false);
                widget.onChanged('');
              },
              child: Container(
                margin: const EdgeInsets.all(10),
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  color: AppColors.greyLight,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.close_rounded,
                  size: 12,
                  color: AppColors.greyDark,
                ),
              ),
            )
          else
            const SizedBox(width: 14),
        ],
      ),
    );
  }
}

// ─── Filter Chips (single merged row) ────────────────────────────────────────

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
    // Status options
    final statusOptions = <_ChipData>[
      _ChipData(
        label: isAmharic ? 'ሁሉም' : 'All',
        color: AppColors.blue,
        isSelected: selectedStatus == null,
        onTap: () => onStatusChanged(null),
      ),
      _ChipData(
        label: isAmharic ? 'ተሳክቷል' : 'Success',
        color: AppColors.success,
        isSelected: selectedStatus == TransactionStatus.success,
        onTap: () => onStatusChanged(
          selectedStatus == TransactionStatus.success
              ? null
              : TransactionStatus.success,
        ),
      ),
      _ChipData(
        label: isAmharic ? 'በመጠባበቅ' : 'Pending',
        color: AppColors.pending,
        isSelected: selectedStatus == TransactionStatus.expired,
        onTap: () => onStatusChanged(
          selectedStatus == TransactionStatus.expired
              ? null
              : TransactionStatus.expired,
        ),
      ),
      _ChipData(
        label: isAmharic ? 'ጊዜ ያለፈ' : 'Expired',
        color: AppColors.error,
        isSelected: selectedStatus == TransactionStatus.failed,
        onTap: () => onStatusChanged(
          selectedStatus == TransactionStatus.failed
              ? null
              : TransactionStatus.failed,
        ),
      ),
      _ChipData(
        label: 'Telebirr',
        color: Bank.telebirr.color,
        isSelected: selectedBank == Bank.telebirr,
        onTap: () =>
            onBankChanged(selectedBank == Bank.telebirr ? null : Bank.telebirr),
      ),
      _ChipData(
        label: isAmharic ? 'ንግድ ባንክ' : 'CBE',
        color: Bank.cbe.color,
        isSelected: selectedBank == Bank.cbe,
        onTap: () => onBankChanged(selectedBank == Bank.cbe ? null : Bank.cbe),
      ),
    ];

    return Container(
      color: AppColors.greyBackground,
      padding: const EdgeInsets.fromLTRB(0, 6, 0, 10),
      child: SizedBox(
        height: 34,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          itemCount: statusOptions.length,
          separatorBuilder: (_, __) => const SizedBox(width: 8),
          itemBuilder: (_, i) {
            final chip = statusOptions[i];
            return _FilterChip(data: chip);
          },
        ),
      ),
    );
  }
}

class _ChipData {
  final String label;
  final Color color;
  final bool isSelected;
  final VoidCallback onTap;

  const _ChipData({
    required this.label,
    required this.color,
    required this.isSelected,
    required this.onTap,
  });
}

class _FilterChip extends StatelessWidget {
  final _ChipData data;

  const _FilterChip({required this.data});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: data.onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: data.isSelected ? data.color : AppColors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: data.isSelected ? data.color : AppColors.greyLight,
            width: 1.2,
          ),
          boxShadow: data.isSelected
              ? [
                  BoxShadow(
                    color: data.color.withValues(alpha: 0.22),
                    blurRadius: 8,
                    offset: const Offset(0, 3),
                  ),
                ]
              : null,
        ),
        child: Text(
          data.label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: data.isSelected ? FontWeight.w700 : FontWeight.w500,
            color: data.isSelected ? AppColors.white : AppColors.greyDark,
          ),
        ),
      ),
    );
  }
}
