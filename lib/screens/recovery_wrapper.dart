import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../dialogs/reconnect_dialog.dart';
import '../dialogs/reconciliation_dialog.dart';

/// Recovery Wrapper Screen
/// 
/// Phase 3: Network-Aware Recovery UI
/// 
/// Handles recovery state display:
/// - networkRequired: Show reconnect dialog
/// - reconciliationRequired: Show reconciliation dialog
/// - Otherwise: Pass through to child
class RecoveryWrapper extends StatefulWidget {
  final Widget child;
  final RecoveryState recoveryState;
  final List<Map<String, dynamic>>? pendingEvents;

  const RecoveryWrapper({
    super.key,
    required this.child,
    required this.recoveryState,
    this.pendingEvents,
  });

  @override
  State<RecoveryWrapper> createState() => _RecoveryWrapperState();
}

class _RecoveryWrapperState extends State<RecoveryWrapper> {
  @override
  void initState() {
    super.initState();
    
    // Show dialogs after frame is built
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _handleRecoveryState();
    });
  }

  void _handleRecoveryState() {
    switch (widget.recoveryState) {
      case RecoveryState.networkRequired:
        _showReconnectDialog();
        break;
      
      case RecoveryState.reconciliationRequired:
        if (widget.pendingEvents != null) {
          _showReconciliationDialog();
        }
        break;
      
      case RecoveryState.success:
      case RecoveryState.failed:
        // Do nothing - proceed normally
        break;
    }
  }

  Future<void> _showReconnectDialog() async {
    await ReconnectDialog.show(
      context,
      onRetry: () async {
        // Retry recovery
        await _retryRecovery();
      },
    );
  }

  Future<void> _showReconciliationDialog() async {
    await ReconciliationDialog.show(
      context,
      pendingEvents: widget.pendingEvents!,
      onMoveToFailed: () async {
        await _moveEventsToFailed();
      },
      onExit: () {
        SystemNavigator.pop(); // Exit app
      },
    );
  }

  Future<void> _retryRecovery() async {
    // Show loading
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => const Center(
        child: CircularProgressIndicator(),
      ),
    );

    try {
      // TODO: Call recovery function again
      // For now, just wait and check
      await Future.delayed(const Duration(seconds: 2));
      
      // Close loading
      if (mounted) {
        Navigator.of(context).pop();
        
        // Check if still needs reconnect
        // If yes, show dialog again
        _showReconnectDialog();
      }
    } catch (e) {
      debugPrint('❌ Retry recovery failed: $e');
      if (mounted) {
        Navigator.of(context).pop();
        _showReconnectDialog();
      }
    }
  }

  Future<void> _moveEventsToFailed() async {
    // Show loading
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => const Center(
        child: CircularProgressIndicator(),
      ),
    );

    try {
      const platform = MethodChannel('com.example.paybirr/sync_queue');
      
      // Move all orphaned events to failed
      for (final event in widget.pendingEvents!) {
        final eventId = event['id'] as String?;
        if (eventId != null) {
          await platform.invokeMethod('confirmEventAsOrphan', {
            'eventId': eventId,
          });
        }
      }

      // Close loading
      if (mounted) {
        Navigator.of(context).pop();
        
        // Show success message
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('መረጃዎች ወደ Failed Events ተንቀሳቅሰዋል'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      debugPrint('❌ Move to failed failed: $e');
      if (mounted) {
        Navigator.of(context).pop();
        
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('ስህተት፦ $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return widget.child;
  }
}

/// Recovery State Enum
enum RecoveryState {
  success,
  networkRequired,
  reconciliationRequired,
  failed,
}
