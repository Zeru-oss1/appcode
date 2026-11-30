// Task 9 (Maintenance Mode, owner decision 2026-11-28):
// When `maintenance_enabled` is flipped ON in Firebase Remote Config, this
// blocking gate covers both Owner and Employee screens across the entire app
// while the owner's phone keeps silent local-only SMS logging (Rule 6).
// Real-time Remote Config listener unlocks automatically when flipped OFF;
// the "Try again" button also forces an immediate check.
import 'dart:async';

import 'package:flutter/material.dart';

import '../core/core/app_colors.dart';
import '../services/app_session.dart';
import '../services/app_update_service.dart';
import '../services/maintenance_service.dart';

/// Wrap [MaterialApp] with [MaintenanceBackGuard] so its [WidgetsBindingObserver]
/// registers BEFORE [WidgetsApp]/[Navigator]. That guarantees hardware/gesture
/// Back presses during Maintenance are consumed before the Navigator can pop
/// any underlying screen behind [MaintenanceGate]. O97: the same guard also
/// swallows Back while Force update is blocking the app.
class MaintenanceBackGuard extends StatefulWidget {
  final Widget child;
  final MaintenanceService? service;
  final AppUpdateService? appUpdate;

  const MaintenanceBackGuard({
    super.key,
    required this.child,
    this.service,
    this.appUpdate,
  });

  @override
  State<MaintenanceBackGuard> createState() => _MaintenanceBackGuardState();
}

class _MaintenanceBackGuardState extends State<MaintenanceBackGuard>
    with WidgetsBindingObserver {
  late final MaintenanceService _service;
  late final AppUpdateService _appUpdate;

  @override
  void initState() {
    super.initState();
    _service = widget.service ?? MaintenanceService.instance;
    _appUpdate = widget.appUpdate ?? AppUpdateService.instance;
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Future<bool> didPopRoute() async {
    if (_service.isUnderMaintenance || _appUpdate.isForceBlocked) return true;
    return super.didPopRoute();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class MaintenanceGate extends StatefulWidget {
  final Widget child;
  final MaintenanceService? service;
  final bool? isAmharicOverride;

  const MaintenanceGate({
    super.key,
    required this.child,
    this.service,
    this.isAmharicOverride,
  });

  @override
  State<MaintenanceGate> createState() => _MaintenanceGateState();
}

class _MaintenanceGateState extends State<MaintenanceGate>
    with WidgetsBindingObserver {
  late final MaintenanceService _service;
  bool _retrying = false;

  @override
  void initState() {
    super.initState();
    _service = widget.service ?? MaintenanceService.instance;
    _service.addListener(_onServiceChanged);
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _service.removeListener(_onServiceChanged);
    super.dispose();
  }

  void _onServiceChanged() {
    if (!mounted) return;
    setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _service.isUnderMaintenance) {
      unawaited(_service.checkCurrent());
    }
  }

  @override
  Future<bool> didPopRoute() async {
    // Intercept Android hardware back button above Navigator while locked.
    if (_service.isUnderMaintenance) return true;
    return super.didPopRoute();
  }

  Future<void> _handleRetry() async {
    if (_retrying) return;
    setState(() => _retrying = true);
    try {
      await _service.refresh();
    } catch (e) {
      debugPrint('[MaintenanceGate] retry failed: ${e.runtimeType}');
    }
    if (!mounted) return;
    setState(() => _retrying = false);
  }

  @override
  Widget build(BuildContext context) {
    final bool blocked = _service.isUnderMaintenance;
    final bool am =
        widget.isAmharicOverride ?? (AppSession.language == 'አማርኛ');
    final String customMessage = _service.customMessage;
    final String bodyText = customMessage.isNotEmpty
        ? customMessage
        : (am
            ? 'PayBirr በአሁኑ ጊዜ ጥገና ላይ ነው። እባክዎ ትንሽ ቆይተው እንደገና ይሞክሩ።'
            : 'PayBirr is currently under maintenance. Please try again in a few moments.');

    // Keep a constant Stack tree shape so toggling Maintenance ON/OFF never
    // rebuilds the child FocusScope or drops screen state.
    return Stack(
      children: [
        ExcludeSemantics(
          excluding: blocked,
          child: AbsorbPointer(
            absorbing: blocked,
            child: widget.child,
          ),
        ),
        if (blocked)
          Positioned.fill(
            child: PopScope(
            canPop: false,
            child: Material(
              color: Colors.black.withValues(alpha: 0.56),
              child: SafeArea(
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 22,
                      vertical: 24,
                    ),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 380),
                      child: Container(
                        decoration: BoxDecoration(
                          color: AppColors.white,
                          borderRadius: BorderRadius.circular(24),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.16),
                              blurRadius: 24,
                              offset: const Offset(0, 8),
                            ),
                          ],
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: SingleChildScrollView(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Container(
                                height: 4,
                                color: AppColors.blue,
                              ),
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  22,
                                  26,
                                  22,
                                  22,
                                ),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Center(
                                      child: Container(
                                        width: 68,
                                        height: 68,
                                        decoration: BoxDecoration(
                                          color: AppColors.blue
                                              .withValues(alpha: 0.08),
                                          shape: BoxShape.circle,
                                        ),
                                        alignment: Alignment.center,
                                        child: Container(
                                          width: 50,
                                          height: 50,
                                          decoration: BoxDecoration(
                                            color: AppColors.blue
                                                .withValues(alpha: 0.14),
                                            shape: BoxShape.circle,
                                          ),
                                          child: const Icon(
                                            Icons.build_circle_outlined,
                                            size: 28,
                                            color: AppColors.blue,
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 16),
                                    Text(
                                      am
                                          ? 'አፑ ለጥገና ለጊዜው ተዘግቷል'
                                          : 'Temporarily Under Maintenance',
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        fontSize: 18.5,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.black,
                                        height: 1.3,
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                    Text(
                                      bodyText,
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        fontSize: 14,
                                        color: AppColors.greyDark,
                                        height: 1.5,
                                      ),
                                    ),
                                    const SizedBox(height: 22),
                                    SizedBox(
                                      height: 48,
                                      child: ElevatedButton.icon(
                                        onPressed:
                                            _retrying ? null : _handleRetry,
                                        icon: _retrying
                                            ? const SizedBox(
                                                width: 18,
                                                height: 18,
                                                child:
                                                    CircularProgressIndicator(
                                                  strokeWidth: 2.2,
                                                  color: AppColors.white,
                                                ),
                                              )
                                            : const Icon(
                                                Icons.refresh_rounded,
                                                size: 19,
                                              ),
                                        label: Text(
                                          am ? 'እንደገና ሞክር' : 'Try again',
                                          style: const TextStyle(
                                            fontSize: 15,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: AppColors.blue,
                                          foregroundColor: AppColors.white,
                                          elevation: 0,
                                          shape: RoundedRectangleBorder(
                                            borderRadius:
                                                BorderRadius.circular(14),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
