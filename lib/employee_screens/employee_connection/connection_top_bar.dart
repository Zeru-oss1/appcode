import 'package:flutter/material.dart';

// ***** PayBirr Top Bar - Back Button + Split-color Logo *****
// Pay = ሰማያዊ (#1565C0) | birr = አረንጓዴ (#16A34A)
// Material "AppBar" ከባድ ገፅታ (Gradient/Shadow) ሳይሆን ቀላል Flat Row ብቻ ነው

class ConnectionTopBar extends StatelessWidget implements PreferredSizeWidget {
  final VoidCallback onBackPressed;

  const ConnectionTopBar({
    super.key,
    required this.onBackPressed,
  });

  static const Color primaryColor = Color(0xFF1565C0);
  static const Color successGreen = Color(0xFF16A34A);
  static const Color primaryText = Color(0xFF111827);
  static const Color borderColor = Color(0xFFE5E7EB);

  @override
  Size get preferredSize => const Size.fromHeight(56);

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: borderColor, width: 1)),
      ),
      child: SafeArea(
        bottom: false,
        child: SizedBox(
          height: 56,
          child: Row(
            children: [
              IconButton(
                onPressed: onBackPressed,
                icon: const Icon(
                  Icons.arrow_back_ios_new_rounded,
                  color: primaryText,
                  size: 20,
                ),
              ),
              RichText(
                text: const TextSpan(
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                  children: [
                    TextSpan(
                      text: 'Pay',
                      style: TextStyle(color: primaryColor),
                    ),
                    TextSpan(
                      text: 'birr',
                      style: TextStyle(color: successGreen),
                    ),
                  ],
                ),
              ),
              // Owner 2026-11-08: no language choice here; the page keeps the
              // language chosen at login.
            ],
          ),
        ),
      ),
    );
  }
}
