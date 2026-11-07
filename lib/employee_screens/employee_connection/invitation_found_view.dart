import 'package:flutter/material.dart';

// ***** State B: Invitation Found *****

class InvitationFoundView extends StatefulWidget {
  final bool isAmharic;
  final String businessName;
  final String ownerName;
  final String ownerPhone;
  final String invitationTime;
  final bool isConnecting;
  final bool isDeclining;
  final VoidCallback onConnect;
  final VoidCallback onDeclineConfirmed;

  const InvitationFoundView({
    super.key,
    required this.isAmharic,
    required this.businessName,
    required this.ownerName,
    required this.ownerPhone,
    required this.invitationTime,
    required this.isConnecting,
    this.isDeclining = false,
    required this.onConnect,
    required this.onDeclineConfirmed,
  });

  static const Color primaryColor = Color(0xFF1565C0);
  static const Color primaryText = Color(0xFF111827);
  static const Color secondaryText = Color(0xFF6B7280);
  static const Color borderColor = Color(0xFFE5E7EB);
  static const Color errorColor = Color(0xFFDC2626);

  @override
  State<InvitationFoundView> createState() => _InvitationFoundViewState();
}

class _InvitationFoundViewState extends State<InvitationFoundView> {
  bool _confirmOpen = false;

  /// Owner 2026-11-07: accepting makes the role and the shop final, so the
  /// employee confirms first. [ተመለስ] changes nothing.
  Future<void> _confirmConnect() async {
    if (_confirmOpen || widget.isConnecting || widget.isDeclining) return;
    _confirmOpen = true;
    try {
      final am = widget.isAmharic;
      final shop = widget.businessName.trim().isEmpty
          ? (am ? 'ይህ ሱቅ' : 'this shop')
          : widget.businessName.trim();
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(am ? 'ከ$shop ጋር መገናኘት?' : 'Connect with $shop?'),
          content: Text(
            am
                ? 'እርግጠኛ ነዎት ይህ ግብዣ ትክክል ነው? ከተገናኙ በኋላ በራስዎ ሚና ወይም ሱቅ መቀየር አይችሉም፤ ባለቤቱ ከሱቁ ማስወገድ ያስፈልገዋል።'
                : 'Are you sure this invitation is right? After you connect you cannot change your role or shop yourself; the owner has to remove you from the shop.',
            style: const TextStyle(height: 1.45),
          ),
          actions: [
            TextButton(
              key: const ValueKey('connect_confirm_back'),
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(am ? 'ተመለስ' : 'Back'),
            ),
            ElevatedButton(
              key: const ValueKey('connect_confirm_ok'),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(am ? 'አዎ፣ ተገናኝ' : 'Yes, connect'),
            ),
          ],
        ),
      );
      if (ok == true && mounted) widget.onConnect();
    } finally {
      _confirmOpen = false;
    }
  }

  void _showDeclineSheet() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                widget.isAmharic
                    ? 'ይህን ግብዣ ውድቅ ማድረግ ይፈልጋሉ?'
                    : 'Do you want to decline this invitation?',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: InvitationFoundView.primaryText,
                ),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: OutlinedButton(
                  onPressed: () => Navigator.pop(context),
                  style: OutlinedButton.styleFrom(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    side: const BorderSide(
                      color: InvitationFoundView.borderColor,
                    ),
                  ),
                  child: Text(widget.isAmharic ? 'ተመለስ' : 'Go back'),
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  onPressed: () {
                    Navigator.pop(context);
                    widget.onDeclineConfirmed();
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: InvitationFoundView.errorColor,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  child: Text(
                    widget.isAmharic ? 'ውድቅ አድርግ' : 'Decline',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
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

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              widget.isAmharic
                  ? ' እንዲቀላቀሉ ተጋብዘዋል'
                  : ' You\'ve been invited to join this business',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.bold,
                color: InvitationFoundView.primaryText,
              ),
            ),
            const SizedBox(height: 20),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: InvitationFoundView.borderColor),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.04),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _cardRow(
                    '🏢',
                    widget.isAmharic ? 'የንግድ ስም' : 'Business name',
                    widget.businessName,
                  ),
                  const Divider(
                    height: 22,
                    color: InvitationFoundView.borderColor,
                  ),
                  _cardRow(
                    '👤',
                    widget.isAmharic ? 'የቢዝነስ ባለቤት ስም' : 'Owner name',
                    widget.ownerName,
                  ),
                  const Divider(
                    height: 22,
                    color: InvitationFoundView.borderColor,
                  ),
                  _cardRow(
                    '📱',
                    widget.isAmharic ? 'ስልክ' : 'Phone',
                    widget.ownerPhone,
                  ),
                  const Divider(
                    height: 22,
                    color: InvitationFoundView.borderColor,
                  ),
                  _cardRow(
                    '🕒',
                    widget.isAmharic ? 'ግብዣ የተላከበት ጊዜ' : 'Invited at',
                    widget.invitationTime,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              height: 52,
              child: ElevatedButton(
                onPressed: widget.isConnecting || widget.isDeclining
                    ? null
                    : _confirmConnect,
                style: ElevatedButton.styleFrom(
                  backgroundColor: InvitationFoundView.primaryColor,
                  disabledBackgroundColor: InvitationFoundView.primaryColor
                      .withValues(alpha: 0.6),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                child: widget.isConnecting
                    ? Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Text(
                            widget.isAmharic ? 'በመገናኘት ላይ...' : 'Connecting...',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      )
                    : Text(
                        widget.isAmharic ? '🔗 ተቀበል' : '🔗 Connect',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              height: 52,
              child: OutlinedButton(
                onPressed: widget.isConnecting || widget.isDeclining
                    ? null
                    : _showDeclineSheet,
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(
                    color: InvitationFoundView.borderColor,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                child: widget.isDeclining
                    ? Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                          const SizedBox(width: 10),
                          Text(
                            widget.isAmharic
                                ? 'ውድቅ በማድረግ ላይ...'
                                : 'Declining...',
                            style: const TextStyle(
                              color: InvitationFoundView.secondaryText,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      )
                    : Text(
                        widget.isAmharic ? '❌ የተሳሳተ ነው' : '❌ This isn\'t me',
                        style: const TextStyle(
                          color: InvitationFoundView.secondaryText,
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

  Widget _cardRow(String emoji, String label, String value) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(emoji, style: const TextStyle(fontSize: 16)),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontSize: 11.5,
                  color: InvitationFoundView.secondaryText,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                style: const TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.bold,
                  color: InvitationFoundView.primaryText,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
