import 'package:flutter/foundation.dart';

/// O59: "now" for payment-request timers, in the server's clock frame.
///
/// Request times come from the server, so they are compared with
/// phone clock + server offset, never the raw phone clock. A wrong phone
/// clock therefore cannot expire a request early or keep it alive late.
///
/// A manual clock change while the screen is in the foreground is absorbed
/// locally: the wall clock jumps but the monotonic stopwatch does not. The
/// stopwatch stops while the device sleeps, so detection is off in the
/// background; the caller re-reads the server offset on resume instead.
class RequestClock {
  RequestClock({DateTime Function()? wallClock, Stopwatch? stopwatch})
    : _wall = wallClock ?? DateTime.now,
      _stopwatch = (stopwatch ?? Stopwatch())..start();

  /// Smaller differences are ticker jitter, not a clock change.
  static const Duration jumpThreshold = Duration(seconds: 2);

  final DateTime Function() _wall;
  final Stopwatch _stopwatch;
  Duration _offset = Duration.zero;
  bool _hasServerTime = false;
  bool _foreground = true;
  DateTime? _lastWall;
  Duration _lastElapsed = Duration.zero;

  /// False until one server offset was read (offline start = phone clock).
  bool get hasServerTime => _hasServerTime;

  /// Server minus phone clock as currently known.
  Duration get offset => _offset;

  DateTime now() => _wall().add(_offset);

  void setServerOffset(Duration offset) {
    _offset = offset;
    _hasServerTime = true;
    _lastWall = null;
  }

  /// Call from the 1-second ticker.
  void checkForClockChange() {
    if (!_foreground) return;
    final wall = _wall();
    final elapsed = _stopwatch.elapsed;
    final lastWall = _lastWall;
    if (lastWall != null) {
      final drift = wall.difference(lastWall) - (elapsed - _lastElapsed);
      if (drift.abs() > jumpThreshold) {
        _offset -= drift;
        debugPrint('[RequestClock] phone clock changed; compensated');
      }
    }
    _lastWall = wall;
    _lastElapsed = elapsed;
  }

  /// App left the foreground: the device may sleep and stop the stopwatch.
  void pause() {
    _foreground = false;
    _lastWall = null;
  }

  void resume() {
    _foreground = true;
    _lastWall = null;
  }
}
