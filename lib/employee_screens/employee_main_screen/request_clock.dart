import 'package:flutter/foundation.dart';

/// O59: "now" for payment-request timers, in the server's clock frame.
///
/// Request times come from the server, so they are compared with
/// phone clock + server offset, never the raw phone clock. A wrong phone
/// clock therefore cannot expire a request early or keep it alive late.
///
/// A manual clock change while the screen is in the foreground is absorbed
/// locally: the wall clock jumps but the monotonic stopwatch does not. The
/// stopwatch stops while the device sleeps, so for the background the caller
/// uses an anchor on Android's boot clock (`elapsedRealtime`, counts deep
/// sleep, ignores clock changes): no network needed after a resume.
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
  // Boot-clock anchor: server-frame time at a boot-clock reading.
  DateTime? _anchorTime;
  int? _anchorBootMs;

  /// False until one server offset was read (offline start = phone clock).
  bool get hasServerTime => _hasServerTime;

  /// Server minus phone clock as currently known.
  Duration get offset => _offset;

  DateTime now() => _wall().add(_offset);

  void setServerOffset(Duration offset) {
    // The anchor was taken in the old frame; correct it by the same amount
    // so a later resume cannot bring the old error back.
    final anchorTime = _anchorTime;
    if (anchorTime != null) _anchorTime = anchorTime.add(offset - _offset);
    _offset = offset;
    _hasServerTime = true;
    _lastWall = null;
  }

  /// Ties the current server-frame time to a boot-clock reading taken just
  /// now. Valid for the life of this process (boot clock only resets on
  /// reboot).
  void anchorToBootClock(int bootMs) {
    _anchorTime = now();
    _anchorBootMs = bootMs;
  }

  /// After a resume: rebuild the offset from the anchor. False when there is
  /// no usable anchor; the caller then waits for server time.
  bool restoreFromBootClock(int bootMs) {
    final anchorTime = _anchorTime;
    final anchorBootMs = _anchorBootMs;
    if (anchorTime == null || anchorBootMs == null || bootMs < anchorBootMs) {
      return false;
    }
    final trueNow = anchorTime.add(
      Duration(milliseconds: bootMs - anchorBootMs),
    );
    _offset = trueNow.difference(_wall());
    _lastWall = null;
    return true;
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
