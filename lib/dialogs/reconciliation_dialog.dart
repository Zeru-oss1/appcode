import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Reconciliation Dialog
/// 
/// Phase 3: Network-Aware Recovery - Step 3
/// 
/// Shown when app detects pending events with businessId but no pointer document
/// This happens when:
/// - SMS received → queued with businessId
/// - App crashed → pointer/business write lost
/// - User reopens → no business found but events exist
/// 
/// User actions:
/// - Move to Failed: Acknowledge data loss, move events to failed_events
/// - Exit & Restore: User will restore from backup/contact support
class ReconciliationDialog extends StatelessWidget {
  final List<Map<String, dynamic>> pendingEvents;
  final VoidCallback onMoveToFailed;
  final VoidCallback onExit;

  const ReconciliationDialog({
    super.key,
    required this.pendingEvents,
    required this.onMoveToFailed,
    required this.onExit,
  });

  @override
  Widget build(BuildContext context) {
    final eventCount = pendingEvents.length;
    
    return WillPopScope(
      onWillPop: () async => false, // Prevent dismissal by back button
      child: Dialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        child: SingleChildScrollView(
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
                    color: Colors.red.shade100,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.warning_amber_rounded,
                    size: 40,
                    color: Colors.red.shade700,
                  ),
                ),
                
                const SizedBox(height: 20),
                
                // Title
                const Text(
                  'የመረጃ ግጭት ተገኝቷል',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: Colors.red,
                  ),
                  textAlign: TextAlign.center,
                ),
                
                const SizedBox(height: 12),
                
                // Message
                Text(
                  'የተቀመጡ $eventCount የክፍያ መረጃዎች ተገኝተዋል ነገር ግን የንግድዎ መለያ አልተገኘም።\n\n'
                  'ይህ ሊሆን የሚችለው፦\n'
                  '• መተግበሪያው በምዝገባ ላይ ሲሆን ከተዘጋ\n'
                  '• የመረጃው ማመሳሰል ሳይጠናቀቅ ከቀረ\n\n'
                  'እባክዎ ምርጫ ይምረጡ፦',
                  style: const TextStyle(
                    fontSize: 14,
                    color: Colors.black87,
                    height: 1.4,
                  ),
                  textAlign: TextAlign.center,
                ),
                
                const SizedBox(height: 20),
                
                // Event summary
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade100,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.grey.shade300),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'የተቀመጡ መረጃዎች፦',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Colors.black54,
                        ),
                      ),
                      const SizedBox(height: 8),
                      ...pendingEvents.take(3).map((event) {
                        final provider = event['provider_id'] ?? 'Unknown';
                        final amount = event['amount_minor'] ?? 0;
                        final amountBirr = (amount / 100).toStringAsFixed(2);
                        
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Text(
                            '• $provider: $amountBirr ብር',
                            style: const TextStyle(
                              fontSize: 13,
                              color: Colors.black87,
                            ),
                          ),
                        );
                      }),
                      if (eventCount > 3)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            '... እና ${eventCount - 3} ተጨማሪ',
                            style: const TextStyle(
                              fontSize: 12,
                              fontStyle: FontStyle.italic,
                              color: Colors.black54,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                
                const SizedBox(height: 24),
                
                // Buttons
                Column(
                  children: [
                    // Move to Failed button (recommended)
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: () {
                          Navigator.of(context).pop();
                          onMoveToFailed();
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.orange.shade600,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        child: const Text(
                          'መረጃዎችን ወደ Failed Events አንቀሳቅስ',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                    
                    const SizedBox(height: 10),
                    
                    // Exit button
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton(
                        onPressed: () {
                          Navigator.of(context).pop();
                          onExit();
                        },
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        child: const Text(
                          'ውጣ (ድጋፍ ያግኙ)',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                
                const SizedBox(height: 12),
                
                // Info note
                const Text(
                  'ማስታወሻ፦ Failed Events ከዳሽቦርድ እንደገና ማመሳሰል ይቻላል',
                  style: TextStyle(
                    fontSize: 11,
                    color: Colors.black45,
                    fontStyle: FontStyle.italic,
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Show dialog helper
  static Future<void> show(
    BuildContext context, {
    required List<Map<String, dynamic>> pendingEvents,
    required VoidCallback onMoveToFailed,
    required VoidCallback onExit,
  }) {
    return showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => ReconciliationDialog(
        pendingEvents: pendingEvents,
        onMoveToFailed: onMoveToFailed,
        onExit: onExit,
      ),
    );
  }
}
