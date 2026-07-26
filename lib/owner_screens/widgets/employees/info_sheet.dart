import 'package:flutter/material.dart';

void showEmployeePageInfoSheet(BuildContext context, bool isAmharic) {
  showModalBottomSheet(
    context: context,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (context) => Padding(
      padding: const EdgeInsets.all(22),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Icon(
                Icons.info_outline_rounded,
                color: Color(0xFF0052CC),
                size: 26,
              ),
              IconButton(
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            isAmharic
                ? 'ይህ ገፅ ሰራተኞችዎ የትኛውን የክፍያ መልዕክት እንደሚያዩ ለመቆጣጠር ይረዳዎታል።\n\nሰራተኞችዎ የእርስዎን የባንክ ሂሳብ መጠን ማየት አይችሉም። የፈቀዱትን የክፍያ መረጃ ብቻ ያያሉ።'
                : "This page helps you control which payment messages your employees can see.\n\nYour employees cannot see your bank account balance. They only see the payment information you've allowed.",
            style: TextStyle(
              fontSize: 13.5,
              color: Colors.grey.shade700,
              height: 1.6,
            ),
          ),
          const SizedBox(height: 10),
        ],
      ),
    ),
  );
}
