import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// The packaged version and build code, not a hardcoded release label.
class InstalledAppVersion {
  InstalledAppVersion._();
  static const _channel = MethodChannel('com.example.paybirr/app_version');
  static final Future<String?> value = _read();

  static Future<String?> _read() async {
    try {
      final info = await _channel.invokeMapMethod<String, String>(
        'getInstalledVersion',
      );
      final version = info?['version']?.trim();
      final build = info?['build']?.trim();
      return version == null || version.isEmpty || build == null || build.isEmpty
          ? null
          : '$version+$build';
    } catch (e) {
      debugPrint('[InstalledAppVersion] read failed: ${e.runtimeType}');
      return null;
    }
  }

  static String label(AsyncSnapshot<String?> snapshot, bool isAmharic,
      {bool withAppName = false}) {
    final version = snapshot.data;
    if (version != null) {
      if (withAppName) return 'PayBirr v$version';
      return isAmharic ? 'ስሪት $version' : 'Version $version';
    }
    if (withAppName) return 'PayBirr';
    if (snapshot.connectionState != ConnectionState.done) {
      return isAmharic ? 'ስሪቱ እየተነበበ ነው…' : 'Reading version…';
    }
    return isAmharic ? 'የስሪት መረጃ አልተገኘም' : 'Version unavailable';
  }
}

class InstalledAppVersionText extends StatelessWidget {
  const InstalledAppVersionText({super.key, required this.isAmharic,
      this.withAppName = false, this.style});
  final bool isAmharic;
  final bool withAppName;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => FutureBuilder<String?>(
    future: InstalledAppVersion.value,
    builder: (_, snapshot) => Text(
      InstalledAppVersion.label(snapshot, isAmharic, withAppName: withAppName),
      style: style,
    ),
  );
}
