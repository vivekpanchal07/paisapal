import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';

/// "Version 1.0.0 (build 1)", read from the installed app (pubspec.yaml's
/// version). Tests replace it.
final appVersionProvider = FutureProvider<String>((ref) async {
  final info = await PackageInfo.fromPlatform();
  return 'Version ${info.version} (build ${info.buildNumber})';
});
