import 'dart:async';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/widgets.dart';

enum NetStatus { unknown, none, connecting, connected }

/// What the one HTTPS request told us.
/// ok = answered · noRoute = failed at once because there is no way out at all (data
/// switched off, no Wi-Fi) · noAnswer = a way out exists but nothing came back in time
/// (operator package finished, captive portal, weak signal).
enum ProbeResult { ok, noRoute, noAnswer }

/// Fast lookup / route failures mean "no internet at all"; everything else (timeout, TLS
/// error, reset) means "a network is there but it does not deliver".
ProbeResult classifyProbeError(Object e, Duration elapsed) {
  if (e is SocketException && elapsed < const Duration(seconds: 2)) {
    final msg = e.message.toLowerCase();
    final code = e.osError?.errorCode;
    if (msg.contains('failed host lookup') ||
        msg.contains('network is unreachable') ||
        msg.contains('no route to host') ||
        code == 101 || // ENETUNREACH
        code == 113) {
      // EHOSTUNREACH
      return ProbeResult.noRoute;
    }
  }
  return ProbeResult.noAnswer;
}

/// none = no way out (no network, or the request fails at once) · connecting = a network
/// is there but the internet does not answer · connected = the internet answers.
NetStatus decideNetStatus({
  required bool hasNetwork,
  required ProbeResult probe,
}) {
  if (!hasNetwork) return NetStatus.none;
  switch (probe) {
    case ProbeResult.ok:
      return NetStatus.connected;
    case ProbeResult.noRoute:
      return NetStatus.none;
    case ProbeResult.noAnswer:
      return NetStatus.connecting;
  }
}

String netStatusLabel(NetStatus s, {required bool isAmharic}) {
  switch (s) {
    case NetStatus.none:
      return isAmharic ? 'ኢንተርኔት የለም' : 'No internet';
    case NetStatus.connecting:
      return isAmharic ? 'በመገናኘት ላይ…' : 'Connecting…';
    case NetStatus.connected:
      return isAmharic ? 'ተገናኝቷል' : 'Connected';
    case NetStatus.unknown:
      return '';
  }
}

/// One foreground-only probe shared by all status indicators on a screen.
class InternetConnectionMonitor extends ChangeNotifier
    with WidgetsBindingObserver {
  InternetConnectionMonitor({
    Future<bool> Function()? hasNetwork,
    Future<ProbeResult> Function()? probe,
    this.networkChanges,
  }) : _readNetwork = hasNetwork,
       _runProbe = probe;

  final Future<bool> Function()? _readNetwork;
  final Future<ProbeResult> Function()? _runProbe;
  final Stream<Object?>? networkChanges;
  static const _retryEvery = Duration(seconds: 5);
  static const _recheckEvery = Duration(seconds: 60);
  static const _connectedShown = Duration(seconds: 3);

  NetStatus _status = NetStatus.unknown;
  bool _showConnected = false;
  bool _resumed = true;
  bool _checking = false;
  bool _again = false;
  bool _started = false;
  bool _disposed = false;
  Timer? _nextCheck;
  Timer? _hideTimer;
  Timer? _debounce;
  StreamSubscription<Object?>? _sub;

  NetStatus get status => _status;
  bool get visible =>
      _status == NetStatus.none ||
      _status == NetStatus.connecting ||
      (_status == NetStatus.connected && _showConnected);

  void start() {
    if (_started || _disposed) return;
    _started = true;
    WidgetsBinding.instance.addObserver(this);
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _resumed =
        lifecycle != AppLifecycleState.paused &&
        lifecycle != AppLifecycleState.hidden &&
        lifecycle != AppLifecycleState.detached;
    _sub = (networkChanges ?? Connectivity().onConnectivityChanged).listen(
      (_) {
        if (!_resumed || _disposed) return;
        // Android can announce a change before the route actually disappears.
        _debounce?.cancel();
        _debounce = Timer(
          const Duration(milliseconds: 700),
          () => unawaited(_check()),
        );
      },
      onError: (Object e) {
        debugPrint(
          '[ConnectionBadge] connectivity stream error: ${e.runtimeType}',
        );
      },
    );
    unawaited(_check());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _resumed = true;
      unawaited(_check());
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      _resumed = false;
      _nextCheck?.cancel();
      _debounce?.cancel();
    }
  }

  Future<bool> _hasNetwork(bool fallback) async {
    try {
      if (_readNetwork != null) return await _readNetwork();
      final results = await Connectivity().checkConnectivity();
      return results.any((r) => r != ConnectivityResult.none);
    } catch (e) {
      debugPrint(
        '[ConnectionBadge] connectivity read failed: ${e.runtimeType}',
      );
      return fallback;
    }
  }

  Future<ProbeResult> _probe() async {
    final started = DateTime.now();
    HttpClient? client;
    try {
      if (_runProbe != null) return await _runProbe();
      client = HttpClient()..connectionTimeout = const Duration(seconds: 4);
      final request = await client.headUrl(
        Uri.https('firestore.googleapis.com', '/'),
      );
      final response = await request.close().timeout(
        const Duration(seconds: 6),
      );
      await response.drain<void>();
      return ProbeResult.ok;
    } catch (e) {
      debugPrint('[ConnectionBadge] probe failed: ${e.runtimeType}');
      return classifyProbeError(e, DateTime.now().difference(started));
    } finally {
      client?.close(force: true);
    }
  }

  Future<void> _check() async {
    if (!_resumed || _disposed) return;
    if (_checking) {
      _again = true;
      return;
    }
    _nextCheck?.cancel();
    _checking = true;
    try {
      do {
        _again = false;
        var hasNetwork = await _hasNetwork(true);
        if (_disposed || !_resumed) return;
        var probe = ProbeResult.noRoute;
        if (hasNetwork) {
          probe = await _probe();
          if (_disposed || !_resumed) return;
          if (probe != ProbeResult.ok) hasNetwork = await _hasNetwork(true);
        }
        if (_disposed || !_resumed) return;
        _apply(decideNetStatus(hasNetwork: hasNetwork, probe: probe));
      } while (_again && !_disposed && _resumed);
    } finally {
      _checking = false;
      _scheduleNext();
    }
  }

  void _apply(NetStatus next) {
    if (next == _status) return;
    _hideTimer?.cancel();
    _status = next;
    _showConnected = next == NetStatus.connected;
    if (_showConnected) {
      _hideTimer = Timer(_connectedShown, () {
        if (_disposed) return;
        _showConnected = false;
        notifyListeners();
      });
    }
    notifyListeners();
  }

  void _scheduleNext() {
    if (_disposed || !_resumed) return;
    _nextCheck?.cancel();
    _nextCheck = Timer(
      _status == NetStatus.connected ? _recheckEvery : _retryEvery,
      () => unawaited(_check()),
    );
  }

  @override
  void dispose() {
    _disposed = true;
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_sub?.cancel());
    _nextCheck?.cancel();
    _hideTimer?.cancel();
    _debounce?.cancel();
    super.dispose();
  }
}
