// The version shown in the app and given to Telegram: read from the installed
// app, so it always follows `version:` in pubspec.yaml.
import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';

/// "M_1.0.4": M = mobile (the PC version is C_x.y.z).
String appVersion = 'M';

/// To call at startup, in each isolate that uses [appVersion].
Future<void> loadVersion() async {
  try {
    appVersion = 'M_${(await PackageInfo.fromPlatform()).version}';
  } catch (e) {
    debugPrint('version: $e'); // only a label: never blocks the app
  }
}
