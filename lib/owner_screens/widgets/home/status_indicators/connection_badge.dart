import 'dart:async';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../../core/core/app_colors.dart';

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

/// Small, quiet grey pill on the bottom edge of the blue header (owner 2026-11-05).
/// "No internet" and "Connecting…" stay until fixed; "Connected" shows 3 s, then hides.
/// Reachability = one HTTPS request to Firestore's host (nothing is sent but the request
/// line). A verified TLS handshake is required, so a phone that has data switched on but
/// no package (operator walled garden / captive portal) does NOT count as connected.
/// While the app is in the foreground: every 5 s when not connected, every 60 s when
/// connected, and at once on a network change. Paused in the background.
class ConnectionBadge extends StatefulWidget {
  final bool isAmharic;
  const ConnectionBadge({super.key, required this.isAmharic});

  @override
  State<ConnectionBadge> createState() => _ConnectionBadgeState();
}

class _ConnectionBadgeState extends State<ConnectionBadge>
    with WidgetsBindingObserver {
  static const String _probeHost = 'firestore.googleapis.com';
  static const Duration _retryEvery = Duration(seconds: 5);
  static const Duration _recheckEvery = Duration(seconds: 60);
  static const Duration _connectedShown = Duration(seconds: 3);

  NetStatus _status = NetStatus.unknown;
  bool _showConnected = false;
  bool _resumed = true;
  bool _checking = false;
  bool _again = false;
  Timer? _nextCheck;
  Timer? _hideTimer;
  Timer? _debounce;
  StreamSubscription<Object?>? _sub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _sub = Connectivity().onConnectivityChanged.listen(
      (_) {
        // Android reports the change a moment before the network is really gone.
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
    } else if (state == AppLifecycleState.paused) {
      _resumed = false;
      _nextCheck?.cancel();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_sub?.cancel());
    _nextCheck?.cancel();
    _hideTimer?.cancel();
    _debounce?.cancel();
    super.dispose();
  }

  Future<bool> _hasNetwork(bool fallback) async {
    try {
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
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 4);
    try {
      final request = await client.headUrl(Uri.https(_probeHost, '/'));
      final response = await request.close().timeout(
        const Duration(seconds: 6),
      );
      await response.drain<void>();
      return ProbeResult.ok; // any answer over a verified TLS connection
    } catch (e) {
      debugPrint('[ConnectionBadge] probe failed: ${e.runtimeType}');
      return classifyProbeError(e, DateTime.now().difference(started));
    } finally {
      client.close(force: true);
    }
  }

  Future<void> _check() async {
    if (!_resumed || !mounted) return;
    if (_checking) {
      _again = true;
      return;
    }
    _checking = true;
    try {
      do {
        _again = false;
        // unknown → let the real probe decide
        var hasNetwork = await _hasNetwork(true);
        var probe = ProbeResult.noRoute;
        if (hasNetwork) {
          probe = await _probe();
          // The phone may have lost its network while we were probing: look again.
          if (probe != ProbeResult.ok) hasNetwork = await _hasNetwork(true);
        }
        if (!mounted) return;
        _apply(decideNetStatus(hasNetwork: hasNetwork, probe: probe));
      } while (_again && mounted);
    } finally {
      _checking = false;
    }
    _scheduleNext();
  }

  void _apply(NetStatus next) {
    if (next == _status) return;
    _hideTimer?.cancel();
    setState(() {
      _status = next;
      _showConnected = next == NetStatus.connected;
    });
    if (next == NetStatus.connected) {
      _hideTimer = Timer(_connectedShown, () {
        if (mounted) setState(() => _showConnected = false);
      });
    }
  }

  void _scheduleNext() {
    if (!mounted || !_resumed) return;
    _nextCheck?.cancel();
    _nextCheck = Timer(
      _status == NetStatus.connected ? _recheckEvery : _retryEvery,
      () => unawaited(_check()),
    );
  }

  IconData get _icon {
    switch (_status) {
      case NetStatus.none:
        return Icons.wifi_off_rounded;
      case NetStatus.connecting:
        return Icons.sync_rounded;
      case NetStatus.connected:
        return Icons.check_rounded;
      case NetStatus.unknown:
        return Icons.sync_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool visible =
        _status == NetStatus.none ||
        _status == NetStatus.connecting ||
        (_status == NetStatus.connected && _showConnected);
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 220),
      child: visible
          ? Container(
              key: ValueKey(_status),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: AppColors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AppColors.greyLight),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.black.withValues(alpha: 0.06),
                    blurRadius: 4,
                    offset: const Offset(0, 1),
                  ),
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(_icon, size: 11, color: AppColors.greyDark),
                  const SizedBox(width: 4),
                  Text(
                    netStatusLabel(_status, isAmharic: widget.isAmharic),
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w500,
                      color: AppColors.greyDark,
                    ),
                  ),
                ],
              ),
            )
          : const SizedBox.shrink(key: ValueKey('hidden')),
    );
  }
}
