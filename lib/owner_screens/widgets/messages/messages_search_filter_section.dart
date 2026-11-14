import 'package:flutter/material.dart';
import '../../../../core/core/app_colors.dart';

class MessagesSearchFilterSection extends StatelessWidget {
  final bool isAmharic;
  final TextEditingController searchController;
  final ValueChanged<String> onSearchChanged;
  final String selectedFilter;
  final int pendingCount;
  final List<Map<String, dynamic>> bankFilters;
  final ValueChanged<String> onFilterSelected;
  final void Function(String bankKey, bool isFree) onBankFilterTap;
  final bool isPremium;

  /// Task 10 Step 2 (opt-in): the owner-state chips "ሁሉም · ተረጋግጧል · ግምገማ
  /// የሚፈልግ · ያልተጋሩ" (values all / confirmed / review / noRequest) instead of the
  /// old "ሁሉም · የተላለፉ · ያልተላለፉ". false (default) = old chips, unchanged.
  final bool ownerStateChips;

  /// Badge on "ግምገማ የሚፈልግ" when [ownerStateChips] is true.
  final int reviewCount;

  const MessagesSearchFilterSection({
    super.key,
    required this.isAmharic,
    required this.searchController,
    required this.onSearchChanged,
    required this.selectedFilter,
    required this.pendingCount,
    required this.bankFilters,
    required this.onFilterSelected,
    required this.onBankFilterTap,
    this.isPremium = false,
    this.ownerStateChips = false,
    this.reviewCount = 0,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ── Search bar ──────────────────────────────────────────────────────
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
          child: Container(
            decoration: BoxDecoration(
              color: AppColors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.greyLight),
              boxShadow: [
                BoxShadow(
                  color: AppColors.black.withValues(alpha: 0.04),
                  blurRadius: 10,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: TextField(
              controller: searchController,
              onChanged: onSearchChanged,
              style: const TextStyle(fontSize: 14, color: AppColors.black),
              decoration: InputDecoration(
                hintText: isAmharic
                    ? 'በስም፣ በመጠን ወይም በሰራተኛ ይፈልጉ'
                    : 'Search by name, amount or employee',
                hintStyle: const TextStyle(
                  color: AppColors.greyMedium,
                  fontSize: 13.5,
                ),
                prefixIcon: const Icon(
                  Icons.search_rounded,
                  color: AppColors.blue,
                  size: 20,
                ),
                suffixIcon: searchController.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(
                          Icons.close_rounded,
                          color: AppColors.greyMedium,
                          size: 18,
                        ),
                        onPressed: () {
                          searchController.clear();
                          onSearchChanged('');
                        },
                      )
                    : null,
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(
                  vertical: 13,
                  horizontal: 4,
                ),
              ),
            ),
          ),
        ),

        // ── Filter chips ────────────────────────────────────────────────────
        SizedBox(
          height: 36,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            children: [
              _chip(label: isAmharic ? 'ሁሉም' : 'All', value: 'all'),
              if (ownerStateChips) ...[
                _chip(
                  label: isAmharic ? 'ተረጋግጧል' : 'Confirmed',
                  value: 'confirmed',
                ),
                _chip(
                  label: isAmharic ? 'ግምገማ የሚፈልግ' : 'Needs review',
                  value: 'review',
                  badgeCount: reviewCount,
                ),
                _chip(
                  label: isAmharic ? 'ያልተጋሩ' : 'Not shared',
                  value: 'noRequest',
                ),
              ] else ...[
                _chip(
                  label: isAmharic ? 'የተላለፉ' : 'Forwarded',
                  value: 'forwarded',
                ),
                _chip(
                  label: isAmharic ? 'ያልተላለፉ' : 'Pending',
                  value: 'pending',
                  badgeCount: pendingCount,
                ),
              ],
              ...bankFilters.map((bank) {
                final key = bank['key'] as String;
                final isFree = bank['free'] == true || bank['isFree'] == true;
                final displayName = isAmharic
                    ? (bank['am'] as String? ?? key)
                    : (bank['en'] as String? ?? key);
                return _bankChip(
                  key: key,
                  displayName: displayName,
                  isFree: isFree,
                );
              }),
            ],
          ),
        ),
      ],
    );
  }

  Widget _chip({
    required String label,
    required String value,
    int badgeCount = 0,
  }) {
    final bool isSelected = selectedFilter == value;
    return GestureDetector(
      onTap: () => onFilterSelected(value),
      child: Container(
        margin: const EdgeInsets.only(right: 8),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: isSelected ? AppColors.blue : AppColors.greyBackground,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected ? AppColors.blue : AppColors.greyLight,
            width: 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: TextStyle(
                color: isSelected ? AppColors.white : AppColors.greyDark,
                fontWeight: FontWeight.w600,
                fontSize: 12.5,
              ),
            ),
            if (badgeCount > 0) ...[
              const SizedBox(width: 5),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(
                  color: isSelected ? AppColors.white : AppColors.error,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '$badgeCount',
                  style: TextStyle(
                    color: isSelected ? AppColors.blue : AppColors.white,
                    fontSize: 10.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _bankChip({
    required String key,
    required String displayName,
    required bool isFree,
  }) {
    final bool isSelected = selectedFilter == key;
    final bool isLocked = !isFree && !isPremium;

    return GestureDetector(
      onTap: () => onBankFilterTap(key, isFree),
      child: Container(
        margin: const EdgeInsets.only(right: 8),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: isSelected ? AppColors.blue : AppColors.greyBackground,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected ? AppColors.blue : AppColors.greyLight,
            width: 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (isLocked) ...[
              Icon(
                Icons.lock_rounded,
                size: 11,
                color: isSelected ? AppColors.white : AppColors.greyDark,
              ),
              const SizedBox(width: 4),
            ],
            Text(
              displayName,
              style: TextStyle(
                color: isSelected
                    ? AppColors.white
                    : (isLocked ? AppColors.greyDark : AppColors.blue),
                fontWeight: FontWeight.w600,
                fontSize: 12.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
