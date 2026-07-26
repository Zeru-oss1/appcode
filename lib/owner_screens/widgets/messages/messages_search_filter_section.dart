import 'package:flutter/material.dart';

class MessagesSearchFilterSection extends StatelessWidget {
  final bool isAmharic;
  final TextEditingController searchController;
  final ValueChanged<String> onSearchChanged;
  final String selectedFilter;
  final int pendingCount;
  final List<Map<String, dynamic>> bankFilters;
  final ValueChanged<String> onFilterSelected;
  final void Function(String bankName, bool isFree) onBankFilterTap;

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
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ***** Search Bar *****
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
          child: Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.04),
                  blurRadius: 10,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: TextField(
              controller: searchController,
              onChanged: onSearchChanged,
              decoration: InputDecoration(
                hintText: isAmharic
                    ? 'ስም፣ የገንዘብ መጠን፣ ወይም ሰራተኛ ፈልግ...'
                    : 'Search name, amount, or employee...',
                hintStyle: TextStyle(color: Colors.grey.shade400, fontSize: 14),
                prefixIcon: const Icon(Icons.search, color: Color(0xFF9CA3AF)),
                suffixIcon: searchController.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.close, color: Color(0xFF9CA3AF)),
                        onPressed: () {
                          searchController.clear();
                          onSearchChanged('');
                        },
                      )
                    : null,
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(
                  vertical: 14,
                  horizontal: 4,
                ),
              ),
            ),
          ),
        ),

        // ***** Quick Filter Chips *****
        SizedBox(
          height: 38,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            children: [
              _chip(label: isAmharic ? 'ሁሉም' : 'All', value: 'all'),
              const SizedBox(width: 8),
              _chip(
                label: isAmharic ? '🟠 ፈቃድ የሚጠብቁ' : '🟠 Pending',
                value: 'pending',
                badgeCount: pendingCount,
              ),
              const SizedBox(width: 8),
              _chip(
                label: isAmharic ? '🟢 የተላለፉ' : '🟢 Forwarded',
                value: 'forwarded',
              ),
              const SizedBox(width: 8),
              ...bankFilters.map((bank) {
                final name = bank['name'] as String;
                final isFree = bank['isFree'] as bool;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: _bankChip(name: name, isFree: isFree),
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
        padding: const EdgeInsets.symmetric(horizontal: 14),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFF1565C0) : const Color(0xFFF3F4F6),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: TextStyle(
                color: isSelected ? Colors.white : const Color(0xFF1F2937),
                fontWeight: FontWeight.w600,
                fontSize: 13,
              ),
            ),
            if (badgeCount > 0) ...[
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(
                  color: isSelected ? Colors.white : const Color(0xFFDC2626),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '$badgeCount',
                  style: TextStyle(
                    color: isSelected ? const Color(0xFF1565C0) : Colors.white,
                    fontSize: 11,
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

  Widget _bankChip({required String name, required bool isFree}) {
    final bool isSelected = selectedFilter == name;
    return GestureDetector(
      onTap: () => onBankFilterTap(name, isFree),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFF1565C0) : const Color(0xFFF3F4F6),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!isFree) ...[
              Icon(
                Icons.lock,
                size: 12,
                color: isSelected ? Colors.white : const Color(0xFF9CA3AF),
              ),
              const SizedBox(width: 4),
            ],
            Text(
              name,
              style: TextStyle(
                color: isSelected
                    ? Colors.white
                    : (isFree
                          ? const Color(0xFF1F2937)
                          : const Color(0xFF9CA3AF)),
                fontWeight: FontWeight.w600,
                fontSize: 13,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
