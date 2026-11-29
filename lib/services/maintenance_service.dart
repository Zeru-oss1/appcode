import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Immutable snapshot of the Firebase Remote Config Maintenance Mode state.
@immutable
class MaintenanceStatus {
  final bool enabled;
  final String message;

  const MaintenanceStatus({
    required this.enabled,
    required this.message,
  });

  static const MaintenanceStatus off = MaintenanceStatus(
    enabled: false,
    message: '',
  );

  factory MaintenanceStatus.fromMap(Map<Object?, Object?>? raw) {
    if (raw == null) return MaintenanceStatus.off;
    final enabled = raw['enabled'] == true;
    final message = (raw['message'] as String?)?.trim() ?? '';
    return MaintenanceStatus(enabled: enabled, message: message);
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MaintenanceStatus &&
          enabled == other.enabled &&
          message == other.message;

  @override
  int get hashCode => Object.hash(enabled, message);
}

typedef MaintenanceFetcher = Future<MaintenanceStatus> Function();
typedef FirestoreNetworkToggler = Future<void> Function(bool enabled);

/// Task 9 (Maintenance Mode): bridges the native Android Firebase Remote Config
/// real-time listener (`com.example.paybirr/remote_config`) into Flutter for
/// both Owner and Employee apps.
///
/// While Maintenance is active, disables Firestore network traffic so neither
/// Owner nor Employee UI streams read/write cloud data, and re-enables network
/// automatically when Maintenance turns OFF.
class MaintenanceService extends ChangeNotifier {
  static const MethodChannel _channel = MethodChannel(
    'com.example.paybirr/remote_config',
  );

  static final MaintenanceService instance = MaintenanceService();

  final MaintenanceFetcher? _customFetch;
  final MaintenanceFetcher? _customRefresh;
  final FirestoreNetworkToggler? _customNetworkToggler;
  final bool _usePlatformChannel;

  MaintenanceStatus _status = MaintenanceStatus.off;
  bool _initialized = false;
  bool _disposed = false;
  bool _networkPaused = false;

  MaintenanceService({
    MaintenanceFetcher? fetchState,
    MaintenanceFetcher? refreshState,
    FirestoreNetworkToggler? onFirestoreNetworkToggle,
    bool usePlatformChannel = true,
  })  : _customFetch = fetchState,
        _customRefresh = refreshState,
        _customNetworkToggler = onFirestoreNetworkToggle,
        _usePlatformChannel = usePlatformChannel;

  MaintenanceStatus get status => _status;
  bool get isUnderMaintenance => _status.enabled;
  String get customMessage => _status.message;

  /// Registers the native real-time push callback and loads the current state.
  /// Never throws; safe to call once during startup.
  Future<void> initialize() async {
    if (_initialized || _disposed) return;
    _initialized = true;
    if (_usePlatformChannel) {
      try {
        _channel.setMethodCallHandler(_handleNativeCall);
      } catch (e) {
        debugPrint(
          '[MaintenanceService] handler register failed: ${e.runtimeType}',
        );
      }
    }
    await checkCurrent();
  }

  /// Reads the current cached/activated maintenance status from native.
  Future<MaintenanceStatus> checkCurrent() async {
    try {
      final MaintenanceStatus next;
      if (_customFetch != null) {
        next = await _customFetch();
      } else if (_usePlatformChannel) {
        final raw = await _channel
            .invokeMethod<Map<Object?, Object?>>('getMaintenanceState')
            .timeout(const Duration(seconds: 6));
        next = MaintenanceStatus.fromMap(raw);
      } else {
        next = _status;
      }
      _apply(next);
      return _status;
    } catch (e) {
      debugPrint('[MaintenanceService] checkCurrent failed: ${e.runtimeType}');
      return _status;
    }
  }

  /// Triggered by the Maintenance screen's "Try again" button: forces an
  /// immediate Firebase Remote Config fetch (bypassing the 12-hour cache).
  Future<MaintenanceStatus> refresh() async {
    try {
      final MaintenanceStatus next;
      if (_customRefresh != null) {
        next = await _customRefresh();
      } else if (_usePlatformChannel) {
        final raw = await _channel
            .invokeMethod<Map<Object?, Object?>>('refreshMaintenanceState')
            .timeout(const Duration(seconds: 12));
        next = MaintenanceStatus.fromMap(raw);
      } else {
        next = _status;
      }
      _apply(next);
      return _status;
    } catch (e) {
      debugPrint('[MaintenanceService] refresh failed: ${e.runtimeType}');
      return _status;
    }
  }

  @visibleForTesting
  void applyStatusForTest(MaintenanceStatus next) {
    _apply(next);
  }

  Future<void> _handleNativeCall(MethodCall call) async {
    if (call.method != 'onMaintenanceStateChanged') return;
    try {
      final args = call.arguments;
      if (args is Map<Object?, Object?>) {
        _apply(MaintenanceStatus.fromMap(args));
      }
    } catch (e) {
      debugPrint('[MaintenanceService] push parse failed: ${e.runtimeType}');
    }
  }

  void _apply(MaintenanceStatus next) {
    if (_disposed || _status == next) return;
    _status = next;
    _syncFirestoreNetwork(paused: next.enabled);
    notifyListeners();
  }

  void _syncFirestoreNetwork({required bool paused}) {
    if (paused == _networkPaused) return;
    _networkPaused = paused;
    final toggler = _customNetworkToggler;
    if (toggler != null) {
      unawaited(_runNetworkToggle(() => toggler(!paused)));
      return;
    }
    if (!_usePlatformChannel) return;
    unawaited(
      _runNetworkToggle(
        () => paused
            ? FirebaseFirestore.instance.disableNetwork()
            : FirebaseFirestore.instance.enableNetwork(),
      ),
    );
  }

  Future<void> _runNetworkToggle(Future<void> Function() action) async {
    try {
      await action();
    } catch (e) {
      debugPrint(
        '[MaintenanceService] firestore network toggle failed: ${e.runtimeType}',
      );
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
