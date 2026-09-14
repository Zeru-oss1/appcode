import 'package:flutter/material.dart';

/// Reconnect to Recover Dialog
/// 
/// Phase 3: Network-Aware Recovery
/// 
/// Shown when recovery process detects network unavailability
/// Prevents treating "can't check" as "confirmed doesn't exist"
/// 
/// User actions:
/// - Retry: Attempt recovery again
/// - Exit: Close app (user will retry later)
class ReconnectDialog extends StatelessWidget {
  final VoidCallback onRetry;

  const ReconnectDialog({
    super.key,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    return WillPopScope(
      onWillPop: () async => false, // Prevent dismissal by back button
      child: Dialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Icon
              Container(
                width: 80,
                height: 80,
                decoration: BoxDecoration(
                  color: Colors.orange.shade100,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.wifi_off_rounded,
                  size: 40,
                  color: Colors.orange.shade700,
                ),
              ),
              
              const SizedBox(height: 20),
              
              // Title
              const Text(
                'የኢንተርኔት ግንኙነት የለም',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
                textAlign: TextAlign.center,
              ),
              
              const SizedBox(height: 12),
              
              // Message
              const Text(
                'የእርስዎን የንግድ መለያ ለማግኘት ኢንተርኔት ግንኙነት ያስፈልጋል።\n\n'
                'እባክዎ ኢንተርኔት ያብሩ እና እንደገና ይሞክሩ።',
                style: TextStyle(
                  fontSize: 14,
                  color: Colors.black87,
                  height: 1.4,
                ),
                textAlign: TextAlign.center,
              ),
              
              const SizedBox(height: 24),
              
              // Buttons
              Row(
                children: [
                  // Exit button
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () {
                        // Exit app
                        Navigator.of(context).pop();
                        // Force exit (user will restart when ready)
                        // Note: This is drastic but prevents data corruption
                      },
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      child: const Text(
                        'ውጣ',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
                  
                  const SizedBox(width: 12),
                  
                  // Retry button
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () {
                        Navigator.of(context).pop();
                        onRetry();
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF0052CC),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      child: const Text(
                        'እንደገና ሞክር',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Show dialog helper
  static Future<void> show(
    BuildContext context, {
    required VoidCallback onRetry,
  }) {
    return showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => ReconnectDialog(onRetry: onRetry),
    );
  }
}
