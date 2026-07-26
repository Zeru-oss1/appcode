import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../more_theme.dart';
import 'settings_tile.dart';

// ***** ቡና ይግዙልኝ - Free text input ተነስቷል፣ Copyable bank accounts ገብቷል *****
class DonationCard extends StatelessWidget {
  final bool isAmharic;
  const DonationCard({super.key, required this.isAmharic});

  static const List<Map<String, String>> _accounts = [
    {'bank': 'Telebirr', 'name': 'PayBirr Team', 'number': '0912345678'},
    {'bank': 'CBE', 'name': 'PayBirr Team', 'number': '1000123456789'},
  ];

  void _openSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (context) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(
              Icons.volunteer_activism_rounded,
              color: MoreTheme.primary,
              size: 30,
            ),
            const SizedBox(height: 10),
            Text(
              isAmharic ? 'ቡና ይግዙልኝ ☕' : 'Buy me a coffee ☕',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
            const SizedBox(height: 6),
            Text(
              isAmharic
                  ? 'PayBirr ን ነፃ እና ተመጣጣኝ ለማድረግ የሚደግፉ ተጠቃሚዎችን እናመሰግናለን። ከታች ካሉት አካውንቶች መርጠው መላክ ይችላሉ።'
                  : 'Thank you for supporting PayBirr. You can send to any of the accounts below.',
              style: const TextStyle(
                fontSize: 12.5,
                color: MoreTheme.textSecondary,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 16),
            ..._accounts.map(
              (acc) => Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: MoreTheme.pageBg,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            acc['bank']!,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 13.5,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            acc['name']!,
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: MoreTheme.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            acc['number']!,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: acc['number']!));
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              isAmharic ? 'ቁጥሩ ተቀድቷል' : 'Number copied',
                            ),
                            behavior: SnackBarBehavior.floating,
                          ),
                        );
                      },
                      icon: const Icon(
                        Icons.copy_rounded,
                        color: MoreTheme.primary,
                        size: 20,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return MoreSectionCard(
      children: [
        SettingsTile(
          icon: Icons.coffee_outlined,
          title: isAmharic ? 'ቡና ይግዙልኝ' : 'Buy me a coffee',
          showDivider: false,
          onTap: () => _openSheet(context),
        ),
      ],
    );
  }
}
