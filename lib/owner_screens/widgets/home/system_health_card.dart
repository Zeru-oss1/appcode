import 'package:flutter/material.dart';

class SystemHealthCard extends StatefulWidget {
  final bool isAmharic;
  final bool isNotificationListenerActive;
  final bool isInternetConnected;
  final bool isBackgroundServiceActive;
  final VoidCallback? onFixPressed;

  const SystemHealthCard({
    super.key,
    required this.isAmharic,
    required this.isNotificationListenerActive,
    required this.isInternetConnected,
    required this.isBackgroundServiceActive,
    this.onFixPressed,
  });

  @override
  State<SystemHealthCard> createState() => _SystemHealthCardState();
}

class _SystemHealthCardState extends State<SystemHealthCard>
    with SingleTickerProviderStateMixin {
  // --- Design Tokens ---
  static const Color primaryBlue = Color(0xFF0052CC);
  static const Color secondaryTeal = Color(0xFF009B8C);
  static const Color activeGreen = Color(0xFF10B981);
  static const Color errorRed = Color(0xFFDC2626);
  static const Color warningOrange = Color(0xFFF59E0B);
  static const Color backgroundGrey = Color(0xFFF3F4F6);

  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;

  @override
  void initState() {
    super.initState();
    // Subtle Pulse Animation for the Active Dot
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    )..repeat(reverse: true);

    _pulseAnimation = Tween<double>(begin: 0.4, end: 1.0).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  bool get _allHealthy =>
      widget.isNotificationListenerActive &&
      widget.isInternetConnected &&
      widget.isBackgroundServiceActive;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => _showDetailsBottomSheet(context),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        width: double.infinity,
        // Height is implicitly compact when healthy, expands smoothly on error
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          boxShadow: [
            BoxShadow(
              color: primaryBlue.withValues(alpha: 0.06), // Soft blue shadow
              blurRadius: 15,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: _allHealthy ? _buildHealthyState() : _buildErrorState(),
      ),
    );
  }

  // ===========================================================================
  // 1. HEALTHY STATE (COMPACT BANNER)
  // ===========================================================================
  Widget _buildHealthyState() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            // Pulsing Green Dot
            AnimatedBuilder(
              animation: _pulseAnimation,
              builder: (context, child) {
                return Opacity(
                  opacity: _pulseAnimation.value,
                  child: Container(
                    width: 10,
                    height: 10,
                    decoration: const BoxDecoration(
                      color: activeGreen,
                      shape: BoxShape.circle,
                    ),
                  ),
                );
              },
            ),
            const SizedBox(width: 8),
            Text(
              widget.isAmharic ? 'PayBirr ንቁ ነው' : 'PayBirr Active',
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: Color(0xFF1F2937),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        // Compact Status Chips
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _buildSmallChip('🔔', widget.isAmharic ? 'ማሳወቂያ' : 'Notif'),
            _buildSmallChip('🌐', widget.isAmharic ? 'ኢንተርኔት' : 'Net'),
            _buildSmallChip('⚙️', widget.isAmharic ? 'አገልግሎት' : 'Service'),
          ],
        ),
      ],
    );
  }

  Widget _buildSmallChip(String emoji, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: backgroundGrey,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(emoji, style: const TextStyle(fontSize: 12)),
          const SizedBox(width: 4),
          Text(
            label,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: Color(0xFF4B5563),
            ),
          ),
          const SizedBox(width: 4),
          const Icon(Icons.check, size: 12, color: activeGreen),
        ],
      ),
    );
  }

  // ===========================================================================
  // 2. ERROR STATE (ACTIONABLE)
  // ===========================================================================
  Widget _buildErrorState() {
    final bool isNotifError = !widget.isNotificationListenerActive;

    final String title = isNotifError
        ? (widget.isAmharic
              ? 'የማሳወቂያ ፈቃድ ያስፈልጋል'
              : 'Notification Access Required')
        : (widget.isAmharic
              ? 'የኢንተርኔት ግንኙነት ተቋርጧል'
              : 'Internet Connection Lost');

    final String subtitle = isNotifError
        ? (widget.isAmharic
              ? 'የክፍያ መልዕክቶችን ማንበብ አልተቻለም።'
              : 'Payment messages cannot be detected.')
        : (widget.isAmharic
              ? 'መልዕክቶችን ማስተላለፍ አልተቻለም።'
              : 'Messages cannot be forwarded.');

    final String btnText = isNotifError
        ? (widget.isAmharic ? 'አሁን አስተካክል' : 'Fix Now')
        : (widget.isAmharic ? 'አገናኝ' : 'Reconnect');

    final Color errorThemeColor = isNotifError ? errorRed : warningOrange;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: errorThemeColor.withValues(alpha: 0.1),
            shape: BoxShape.circle,
          ),
          child: Icon(
            isNotifError
                ? Icons.notifications_off_rounded
                : Icons.wifi_off_rounded,
            color: errorThemeColor,
            size: 20,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF1F2937),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: const TextStyle(fontSize: 12, color: Color(0xFF6B7280)),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        // Action Button with Gradient
        InkWell(
          onTap: widget.onFixPressed,
          borderRadius: BorderRadius.circular(8),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [primaryBlue, secondaryTeal],
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
              ),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              btnText,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ),
      ],
    );
  }

  // ===========================================================================
  // 3. BOTTOM SHEET (DETAILED STATUS)
  // ===========================================================================
  void _showDetailsBottomSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) {
        return Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Text(
                widget.isAmharic ? 'የስርዓት ሁኔታ ዝርዝር' : 'System Status Details',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF1F2937),
                ),
              ),
              const SizedBox(height: 20),
              _buildBottomSheetRow(
                icon: Icons.notifications_active_rounded,
                title: widget.isAmharic
                    ? 'የማሳወቂያ መስማት'
                    : 'Notification Listener',
                isActive: widget.isNotificationListenerActive,
                activeText: widget.isAmharic ? 'ገባሪ' : 'Active',
                inactiveText: widget.isAmharic ? 'ተቋርጧል' : 'Disabled',
              ),
              _buildBottomSheetRow(
                icon: Icons.wifi_rounded,
                title: widget.isAmharic
                    ? 'የኢንተርኔት ግንኙነት'
                    : 'Internet Connection',
                isActive: widget.isInternetConnected,
                activeText: widget.isAmharic ? 'ተገናኝቷል' : 'Connected',
                inactiveText: widget.isAmharic ? 'ተቋርጧል' : 'Disconnected',
              ),
              _buildBottomSheetRow(
                icon: Icons.settings_applications_rounded,
                title: widget.isAmharic
                    ? 'የበስተጀርባ አገልግሎት'
                    : 'Background Service',
                isActive: widget.isBackgroundServiceActive,
                activeText: widget.isAmharic ? 'እየሰራ ነው' : 'Running',
                inactiveText: widget.isAmharic ? 'ቆሟል' : 'Stopped',
              ),
              const SizedBox(height: 20),
            ],
          ),
        );
      },
    );
  }

  Widget _buildBottomSheetRow({
    required IconData icon,
    required String title,
    required bool isActive,
    required String activeText,
    required String inactiveText,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: isActive
                  ? activeGreen.withValues(alpha: 0.1)
                  : errorRed.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(
              icon,
              size: 20,
              color: isActive ? activeGreen : errorRed,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF374151),
                  ),
                ),
                Text(
                  isActive ? activeText : inactiveText,
                  style: TextStyle(
                    fontSize: 13,
                    color: isActive ? activeGreen : errorRed,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          if (isActive)
            const Icon(Icons.check_circle_rounded, color: activeGreen, size: 20)
          else
            const Icon(Icons.error_rounded, color: errorRed, size: 20),
        ],
      ),
    );
  }
}
