import 'package:flutter/material.dart';
import '../../../core/core/app_colors.dart';
import '../../../owner_screens/more/widgets/settings_tile.dart';

/// ችግር ያሳውቁን / Report a Problem
/// Owner እና Employee ሁለቱም ይህን shared tile ይጠቀማሉ.
/// BottomSheet ውስጥ: category selector + description field + send button.
class SharedReportProblemTile extends StatelessWidget {
  final bool isAmharic;
  final bool showDivider;

  const SharedReportProblemTile({
    super.key,
    required this.isAmharic,
    this.showDivider = false,
  });

  void _openSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => _ReportProblemSheet(isAmharic: isAmharic),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SettingsTile(
      icon: Icons.flag_outlined,
      title: isAmharic ? 'ችግሮችን ያሳውቁን' : 'Report a Problem',
      subtitle: isAmharic
          ? 'ያጋጠምዎትን ችግር ይግለጹልን'
          : 'Tell us about any issue you faced',
      showDivider: showDivider,
      onTap: () => _openSheet(context),
    );
  }
}

// ══════════════════════════════════════════════════════════════════════════════
// Bottom sheet
// ══════════════════════════════════════════════════════════════════════════════

class _ReportProblemSheet extends StatefulWidget {
  final bool isAmharic;
  const _ReportProblemSheet({required this.isAmharic});

  @override
  State<_ReportProblemSheet> createState() => _ReportProblemSheetState();
}

class _ReportProblemSheetState extends State<_ReportProblemSheet> {
  final _descCtrl = TextEditingController();
  String? _selectedCategory;
  bool _sending = false;

  bool get isAmharic => widget.isAmharic;

  // Category options — Amharic & English
  List<Map<String, String>> get _categories => [
        {
          'am': 'ክፍያ ላይ ችግር',
          'en': 'Payment Issue',
          'icon': 'payment',
        },
        {
          'am': 'ግንኙነት ላይ ችግር',
          'en': 'Connection Issue',
          'icon': 'wifi_off',
        },
        {
          'am': 'መግቢያ ላይ ችግር',
          'en': 'Login Issue',
          'icon': 'lock',
        },
        {
          'am': 'ሌላ ችግር',
          'en': 'Other',
          'icon': 'more_horiz',
        },
      ];

  IconData _iconFor(String key) {
    switch (key) {
      case 'payment':
        return Icons.payment_outlined;
      case 'wifi_off':
        return Icons.wifi_off_outlined;
      case 'lock':
        return Icons.lock_outline;
      default:
        return Icons.more_horiz_rounded;
    }
  }

  void _submit() async {
    if (_selectedCategory == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isAmharic
                ? 'እባክዎ የችግሩን ዓይነት ይምረጡ'
                : 'Please select a problem category',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    if (_descCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isAmharic
                ? 'እባክዎ ችግሩን ይግለጹ'
                : 'Please describe the problem',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    setState(() => _sending = true);
    // TODO(Firebase): send report to Firestore
    await Future.delayed(const Duration(milliseconds: 800));
    if (!mounted) return;
    setState(() => _sending = false);
    Navigator.pop(context);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          isAmharic
              ? '✅ ሪፖርትዎ ደርሶናል። ምስጋናችን ይድረስዎ!'
              : '✅ Report received. Thank you!',
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  void dispose() {
    _descCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 28,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Drag handle
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.greyLight,
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
            const SizedBox(height: 18),

            // Title
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppColors.blue.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.flag_outlined,
                    color: AppColors.blue,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isAmharic ? 'ችግሮችን ያሳውቁን' : 'Report a Problem',
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                        color: AppColors.black,
                      ),
                    ),
                    Text(
                      isAmharic
                          ? 'ያጋጠምዎትን ችግር ይግለጹልን'
                          : 'Help us improve by reporting issues',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.greyDark,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 24),

            // Category label
            Text(
              isAmharic ? 'የችግሩ ዓይነት' : 'Problem Category',
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.greyDark,
              ),
            ),
            const SizedBox(height: 10),

            // Category chips
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _categories.map((cat) {
                final label = isAmharic ? cat['am']! : cat['en']!;
                final isSelected = _selectedCategory == label;
                return GestureDetector(
                  onTap: () => setState(() => _selectedCategory = label),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? AppColors.blue
                          : AppColors.greyBackground,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color:
                            isSelected ? AppColors.blue : AppColors.greyLight,
                        width: 1.2,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _iconFor(cat['icon']!),
                          size: 14,
                          color: isSelected
                              ? AppColors.white
                              : AppColors.greyDark,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          label,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: isSelected
                                ? AppColors.white
                                : AppColors.black,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 20),

            // Description label
            Text(
              isAmharic ? 'ችግሩን ይግለጹ' : 'Describe the Problem',
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.greyDark,
              ),
            ),
            const SizedBox(height: 8),

            // Text field
            TextField(
              controller: _descCtrl,
              maxLines: 4,
              decoration: InputDecoration(
                hintText: isAmharic
                    ? 'ምን ችግር አጋጠምዎ? ዝርዝሩን ይፃፉ...'
                    : 'What happened? Describe in detail...',
                hintStyle: const TextStyle(
                  color: AppColors.greyMedium,
                  fontSize: 13,
                ),
                filled: true,
                fillColor: AppColors.greyBackground,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide:
                      const BorderSide(color: AppColors.blue, width: 1.5),
                ),
                contentPadding: const EdgeInsets.all(14),
              ),
            ),
            const SizedBox(height: 20),

            // Send button
            SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton.icon(
                onPressed: _sending ? null : _submit,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.blue,
                  foregroundColor: AppColors.white,
                  disabledBackgroundColor:
                      AppColors.blue.withValues(alpha: 0.5),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  elevation: 0,
                ),
                icon: _sending
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          color: AppColors.white,
                          strokeWidth: 2,
                        ),
                      )
                    : const Icon(Icons.send_outlined, size: 18),
                label: Text(
                  isAmharic ? 'ላክ' : 'Send Report',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
