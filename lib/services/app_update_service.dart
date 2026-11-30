import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// O97: what the app must show for the installed build.
enum AppUpdateDecision { none, soft, force }

/// O97: raw numbers from Firebase Remote Config plus the installed build
/// (Android `versionCode`, i.e. the `+N` in `pubspec.yaml`).
@immutable
class AppUpdateConfig {
  final int installedBuild;
  final int minSupportedBuild;
  final int latestBuild;
  final String url;
  final String messageAm;
  final String messageEn;
  final String packageName;

  const AppUpdateConfig({
    required this.installedBuild,
    required this.minSupportedBuild,
    required this.latestBuild,
    this.url = '',
    this.messageAm = '',
    this.messageEn = '',
    this.packageName = '',
  });

  static const AppUpdateConfig off = AppUpdateConfig(
    installedBuild: 0,
    minSupportedBuild: 0,
    latestBuild: 0,
  );

  factory AppUpdateConfig.fromMap(Map<Object?, Object?>? raw) {
    if (raw == null) return AppUpdateConfig.off;
    int asInt(Object? v) => v is int ? v : (v is num ? v.toInt() : 0);
    String asStr(Object? v) => v is String ? v.trim() : '';
    return AppUpdateConfig(
      installedBuild: asInt(raw['installedBuild']),
      minSupportedBuild: asInt(raw['minSupportedBuild']),
      latestBuild: asInt(raw['latestBuild']),
      url: asStr(raw['url']),
      messageAm: asStr(raw['messageAm']),
      messageEn: asStr(raw['messageEn']),
      packageName: asStr(raw['packageName']),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AppUpdateConfig &&
          installedBuild == other.installedBuild &&
          minSupportedBuild == other.minSupportedBuild &&
          latestBuild == other.latestBuild &&
          url == other.url &&
          messageAm == other.messageAm &&
          messageEn == other.messageEn &&
          packageName == other.packageName;

  @override
  int get hashCode => Object.hash(installedBuild, minSupportedBuild,
      latestBuild, url, messageAm, messageEn, packageName);
}

/// O97 V1 allowlist — the ONLY links "Update" may open:
/// - `https://t.me/Etpaybirr` (the owner's Telegram channel; trailing `/` ok)
/// - `https://play.google.com/store/apps/details?id=<this app's package>`
/// Anything else (other Telegram channels, YouTube, Facebook, Drive, http,
/// intent:, other ports, user-info) returns null → no Force/Soft (fail open).
/// A new link needs a new APK first — SIDE_TASKS `O149`.
const String appUpdateTelegramPath = '/etpaybirr';

/// O97: returns the link the "Update" button opens, or null when it must not
/// open anything. An empty Console value is null too: PayBirr is not on Play
/// Store yet, so no Play URL is invented.
Uri? resolveAppUpdateUrl(String raw, String packageName) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return null;
  final uri = Uri.tryParse(trimmed);
  if (uri == null ||
      uri.scheme != 'https' ||
      uri.userInfo.isNotEmpty ||
      uri.hasFragment ||
      (uri.hasPort && uri.port != 443)) {
    return null;
  }
  final host = uri.host.toLowerCase();
  if (host == 't.me') {
    var path = uri.path.toLowerCase();
    if (path.endsWith('/')) path = path.substring(0, path.length - 1);
    if (path != appUpdateTelegramPath || uri.hasQuery) return null;
    return uri;
  }
  if (host == 'play.google.com') {
    if (packageName.isEmpty ||
        uri.path != '/store/apps/details' ||
        uri.queryParameters['id'] != packageName) {
      return null;
    }
    return uri;
  }
  return null;
}

/// O97: pure decision, integer build numbers only.
/// - installed build unknown (0) → none (fail open)
/// - min > latest while latest > 0 → Console mistake → none (fail open)
/// - link empty or not allowed → none (fail open)
/// - installed < min → force; installed < latest → soft; otherwise none.
AppUpdateDecision decideAppUpdate(AppUpdateConfig c) {
  if (c.installedBuild <= 0) return AppUpdateDecision.none;
  if (c.latestBuild > 0 && c.minSupportedBuild > c.latestBuild) {
    return AppUpdateDecision.none;
  }
  final needsForce =
      c.minSupportedBuild > 0 && c.installedBuild < c.minSupportedBuild;
  final needsSoft = c.latestBuild > 0 && c.installedBuild < c.latestBuild;
  if (!needsForce && !needsSoft) return AppUpdateDecision.none;
  if (resolveAppUpdateUrl(c.url, c.packageName) == null) {
    return AppUpdateDecision.none;
  }
  return needsForce ? AppUpdateDecision.force : AppUpdateDecision.soft;
}

typedef AppUpdateFetcher = Future<AppUpdateConfig> Function();

/// O97: Force/Soft app update bridge, built like Maintenance:
/// - values come from native `RemotePatternSync` (the single Remote Config
///   owner) over `com.example.paybirr/app_update`;
/// - the first read is local only (persisted last values, no network), and the
///   app does not accept touches until it finishes, so a cached Force blocks
///   from the first tap;
/// - later Console changes are pushed by the real-time listener. No Firestore
///   read. UI only — SMS capture, SQLite and matching never read this.
class AppUpdateService extends ChangeNotifier {
  static const MethodChannel _channel = MethodChannel(
    'com.example.paybirr/app_update',
  );
  static const String _snoozeKey = 'o97_soft_snooze';
  static const Duration softSnooze = Duration(hours: 24);

  static final AppUpdateService instance = AppUpdateService();

  final AppUpdateFetcher? _customFetch;
  final AppUpdateFetcher? _customRefresh;
  final bool _usePlatformChannel;
  final DateTime Function() _now;

  AppUpdateConfig _config = AppUpdateConfig.off;
  bool _initialized = false;
  bool _disposed = false;
  bool _ready;
  int _snoozedLatest = 0;
  int _snoozedAtMs = 0;
  int _openPopups = 0;

  /// Counts open dialogs / bottom sheets so the Soft notice never covers a
  /// payment pop-up; it appears once they close.
  late final NavigatorObserver navigatorObserver = _PopupObserver(this);

  AppUpdateService({
    AppUpdateFetcher? fetchConfig,
    AppUpdateFetcher? refreshConfig,
    bool usePlatformChannel = true,
    DateTime Function()? now,
  })  : _customFetch = fetchConfig,
        _customRefresh = refreshConfig,
        _usePlatformChannel = usePlatformChannel,
        _now = now ?? DateTime.now,
        _ready = !usePlatformChannel && fetchConfig == null;

  AppUpdateConfig get config => _config;
  AppUpdateDecision get decision => decideAppUpdate(_config);
  bool get isForceBlocked => decision == AppUpdateDecision.force;
  Uri? get updateUri => resolveAppUpdateUrl(_config.url, _config.packageName);

  /// False until the first local read finished (success, error or timeout).
  bool get isReady => _ready;

  bool get showSoftNotice {
    if (decision != AppUpdateDecision.soft || _openPopups > 0) return false;
    if (_snoozedLatest == _config.latestBuild) {
      final elapsed = _now().millisecondsSinceEpoch - _snoozedAtMs;
      if (elapsed >= 0 && elapsed < softSnooze.inMilliseconds) return false;
    }
    return true;
  }

  /// Never throws; call once at startup.
  Future<void> initialize() async {
    if (_initialized || _disposed) return;
    _initialized = true;
    try {
      await _loadSnooze();
      if (_usePlatformChannel) {
        try {
          _channel.setMethodCallHandler(_handleNativeCall);
        } catch (e) {
          debugPrint(
              '[AppUpdateService] handler register failed: ${e.runtimeType}');
        }
      }
      await checkCurrent();
    } finally {
      _markReady();
    }
  }

  /// Local-only read of the last activated values (native persisted store).
  Future<AppUpdateConfig> checkCurrent() => _read(
        _customFetch,
        'getAppUpdateState',
        const Duration(seconds: 6),
      );

  /// "Try again" on the Force screen: immediate Remote Config fetch
  /// (native side rate-limits it to once per 15 s).
  Future<AppUpdateConfig> refresh() => _read(
        _customRefresh,
        'refreshAppUpdateState',
        const Duration(seconds: 20),
      );

  Future<AppUpdateConfig> _read(
    AppUpdateFetcher? custom,
    String method,
    Duration timeout,
  ) async {
    try {
      final AppUpdateConfig next;
      if (custom != null) {
        next = await custom();
      } else if (_usePlatformChannel) {
        final raw = await _channel
            .invokeMethod<Map<Object?, Object?>>(method)
            .timeout(timeout);
        next = AppUpdateConfig.fromMap(raw);
      } else {
        next = _config;
      }
      _apply(next);
    } catch (e) {
      debugPrint('[AppUpdateService] $method failed: ${e.runtimeType}');
    }
    return _config;
  }

  /// "Later" on the Soft notice: hidden for 24 h for this latest build only;
  /// a newer latest build shows it again.
  Future<void> snoozeSoft() async {
    _snoozedLatest = _config.latestBuild;
    _snoozedAtMs = _now().millisecondsSinceEpoch;
    _notify();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_snoozeKey, '$_snoozedLatest:$_snoozedAtMs');
    } catch (e) {
      debugPrint('[AppUpdateService] snooze save failed: ${e.runtimeType}');
    }
  }

  Future<void> _loadSnooze() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final parts = (prefs.getString(_snoozeKey) ?? '').split(':');
      if (parts.length == 2) {
        _snoozedLatest = int.tryParse(parts[0]) ?? 0;
        _snoozedAtMs = int.tryParse(parts[1]) ?? 0;
      }
    } catch (e) {
      debugPrint('[AppUpdateService] snooze load failed: ${e.runtimeType}');
    }
  }

  @visibleForTesting
  void applyConfigForTest(AppUpdateConfig next) => _apply(next);

  Future<void> _handleNativeCall(MethodCall call) async {
    if (call.method != 'onAppUpdateStateChanged') return;
    try {
      final args = call.arguments;
      if (args is Map<Object?, Object?>) {
        _apply(AppUpdateConfig.fromMap(args));
      }
    } catch (e) {
      debugPrint('[AppUpdateService] push parse failed: ${e.runtimeType}');
    }
  }

  void _apply(AppUpdateConfig next) {
    if (_disposed || _config == next) return;
    final previous = decideAppUpdate(_config);
    _config = next;
    final now = decideAppUpdate(next);
    if (next.latestBuild > 0 && next.minSupportedBuild > next.latestBuild) {
      debugPrint(
        '[AppUpdateService] app_min_supported_build > app_latest_build: ignored (fail open)',
      );
    }
    if (previous != now) {
      debugPrint('[AppUpdateService] decision ${previous.name} -> ${now.name}');
    }
    notifyListeners();
  }

  void _markReady() {
    if (_ready) return;
    _ready = true;
    _notify();
  }

  void _popupOpened() {
    _openPopups++;
    _notify();
  }

  void _popupClosed() {
    if (_openPopups > 0) _openPopups--;
    _notify();
  }

  void _notify() {
    if (_disposed) return;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

class _PopupObserver extends NavigatorObserver {
  final AppUpdateService _service;
  _PopupObserver(this._service);

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is PopupRoute) _service._popupOpened();
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is PopupRoute) _service._popupClosed();
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is PopupRoute) _service._popupClosed();
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    if (oldRoute is PopupRoute) _service._popupClosed();
    if (newRoute is PopupRoute) _service._popupOpened();
  }
}
