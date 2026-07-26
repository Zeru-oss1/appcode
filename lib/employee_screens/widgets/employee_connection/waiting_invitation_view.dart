import 'package:flutter/material.dart';

// ***** State A: Waiting / Offline / Invitation Expired *****

enum WaitingSubState { waiting, offline, expired }

class WaitingInvitationView extends StatefulWidget {
  final bool isAmharic;
  final WaitingSubState subState;
  final String employeePhone;
  final bool isOnline;
  final VoidCallback onRefresh;

  const WaitingInvitationView({
    super.key,
    required this.isAmharic,
    required this.subState,
    required this.employeePhone,
    required this.isOnline,
    required this.onRefresh,
  });

  @override
  State<WaitingInvitationView> createState() => _WaitingInvitationViewState();
}

class _WaitingInvitationViewState extends State<WaitingInvitationView>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseController;
  bool _isRefreshing = false;

  static const Color primaryColor = Color(0xFF1565C0);
  static const Color surfaceColor = Color(0xFFF8F9FA);
  static const Color primaryText = Color(0xFF111827);
  static const Color secondaryText = Color(0xFF6B7280);
  static const Color borderColor = Color(0xFFE5E7EB);
  static const Color successColor = Color(0xFF16A34A);
  static const Color errorColor = Color(0xFFDC2626);

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    )..repeat();
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  Future<void> _handleRefresh() async {
    setState(() => _isRefreshing = true);
    await Future.delayed(const Duration(milliseconds: 900));
    widget.onRefresh();
    if (mounted) setState(() => _isRefreshing = false);
  }

  @override
  Widget build(BuildContext context) {
    switch (widget.subState) {
      case WaitingSubState.offline:
        return _buildStatusView(
          icon: Icons.wifi_off_rounded,
          iconColor: secondaryText,
          title: widget.isAmharic ? 'ኢንተርኔት የለም' : 'No Internet',
          subtitle: widget.isAmharic
              ? 'እባክዎ ግንኙነትዎን ያረጋግጡ።'
              : 'Please check your connection.',
          buttonLabel: widget.isAmharic ? 'እንደገና ሞክር' : 'Try Again',
        );
      case WaitingSubState.expired:
        return _buildStatusView(
          icon: Icons.hourglass_disabled_rounded,
          iconColor: errorColor,
          title: widget.isAmharic ? 'ግብዣው ተሰርዟል' : 'Invitation Cancelled',
          subtitle: widget.isAmharic
              ? 'እባክዎ ባለቤትዎን እንደገና እንዲጋብዝዎ ይጠይቁ/ ያነጋግሩ።'
              : 'Please ask your employer to invite you again.',
          buttonLabel: widget.isAmharic ? 'አድስ' : 'Refresh',
        );
      case WaitingSubState.waiting:
        return _buildWaitingView();
    }
  }

  Widget _buildStatusView({
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
    required String buttonLabel,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 64, color: iconColor),
            const SizedBox(height: 20),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: primaryText,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 14,
                color: secondaryText,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 28),
            _buildRefreshButton(buttonLabel),
          ],
        ),
      ),
    );
  }

  Widget _buildWaitingView() {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 140,
              height: 140,
              child: AnimatedBuilder(
                animation: _pulseController,
                builder: (context, child) {
                  return Stack(
                    alignment: Alignment.center,
                    children: [
                      _ripple(0.0),
                      _ripple(0.33),
                      _ripple(0.66),
                      Container(
                        width: 64,
                        height: 64,
                        decoration: const BoxDecoration(
                          color: primaryColor,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.hourglass_top_rounded,
                          color: Colors.white,
                          size: 28,
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
            const SizedBox(height: 24),
            Text(
              widget.isAmharic
                  ? '⏳ የቢዝነስ ባለቤቱ እስኪጨምርዎ እየጠበቅን ነው'
                  : '⏳ Waiting for the business owner to add you',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.bold,
                color: primaryText,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              widget.isAmharic
                  ? 'የቢዝነስ ባለቤቱ የእርስዎን ስልክ ቁጥር በአፑ ላይ ሲያስገባ ይህ ገጽ በራሱ ይቀየራል። አፑን ዘግተው ቢወጡም ሲመለሱ እዚሁ ያገኙታል።'
                  : 'When your employer enters your phone number in their app, this screen updates automatically. If you close the app, you\'ll find it here when you return.',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 13.5,
                color: secondaryText,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 24),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: surfaceColor,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: borderColor),
              ),
              child: Column(
                children: [
                  _infoRow(
                    Icons.phone_iphone_rounded,
                    widget.isAmharic ? 'የእርስዎ ስልክ' : 'Your phone',
                    widget.employeePhone,
                  ),
                  const SizedBox(height: 10),
                  _infoRow(
                    Icons.wifi_rounded,
                    widget.isAmharic ? 'ኢንተርኔት' : 'Internet',
                    widget.isAmharic ? 'ተገናኝቷል' : 'Connected',
                    valueColor: successColor,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            _buildRefreshButton(widget.isAmharic ? '🔄 አድስ' : '🔄 Refresh'),
          ],
        ),
      ),
    );
  }

  Widget _ripple(double delay) {
    final t = ((_pulseController.value + delay) % 1.0);
    return Opacity(
      opacity: (1 - t).clamp(0.0, 1.0) * 0.5,
      child: Container(
        width: 60 + (t * 80),
        height: 60 + (t * 80),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: primaryColor, width: 2),
        ),
      ),
    );
  }

  Widget _infoRow(
    IconData icon,
    String label,
    String value, {
    Color? valueColor,
  }) {
    return Row(
      children: [
        Icon(icon, size: 16, color: secondaryText),
        const SizedBox(width: 8),
        Text(
          label,
          style: const TextStyle(fontSize: 12.5, color: secondaryText),
        ),
        const Spacer(),
        Text(
          value,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.bold,
            color: valueColor ?? primaryText,
          ),
        ),
      ],
    );
  }

  Widget _buildRefreshButton(String label) {
    return SizedBox(
      height: 48,
      child: OutlinedButton(
        onPressed: _isRefreshing ? null : _handleRefresh,
        style: OutlinedButton.styleFrom(
          side: const BorderSide(color: primaryColor, width: 1.4),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 24),
        ),
        child: _isRefreshing
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: primaryColor,
                ),
              )
            : Text(
                label,
                style: const TextStyle(
                  color: primaryColor,
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                ),
              ),
      ),
    );
  }
}
