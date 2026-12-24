import 'package:flutter/services.dart';

/// Facts about the phone, from android/.../MainActivity.kt.
class PhoneInfo {
  const PhoneInfo({
    required this.sdkInt,
    required this.manufacturer,
    required this.hasAutoStartScreen,
    required this.debuggable,
  });

  final int sdkInt;
  final String manufacturer;

  /// Xiaomi, Oppo, Vivo, Realme and similar: they block background start-up.
  final bool hasAutoStartScreen;

  /// True for debug builds. The phone-number test switch only works then.
  final bool debuggable;

  /// Android 13 and later can block SMS permission for apps installed from
  /// a file ("restricted settings").
  bool get mayRestrictSms => sdkInt >= 33;
}

class PlatformBridge {
  const PlatformBridge();

  static const _channel = MethodChannel('paisapal/platform');

  Future<PhoneInfo> info() async {
    final map = await _channel.invokeMapMethod<String, Object?>('info') ?? {};
    return PhoneInfo(
      sdkInt: map['sdkInt'] as int? ?? 0,
      manufacturer: map['manufacturer'] as String? ?? '',
      hasAutoStartScreen: map['hasAutoStartScreen'] as bool? ?? false,
      debuggable: map['debuggable'] as bool? ?? false,
    );
  }

  Future<bool> acceptPhoneSenders() async =>
      await _channel.invokeMethod<bool>('getAcceptPhoneSenders') ?? false;

  Future<void> setAcceptPhoneSenders(bool value) =>
      _channel.invokeMethod('setAcceptPhoneSenders', value);

  /// Returns false when the phone has no auto-start screen and the app's
  /// settings were opened instead.
  Future<bool> openAutoStartSettings() async =>
      await _channel.invokeMethod<bool>('openAutoStartSettings') ?? false;

  Future<void> openAppSettings() => _channel.invokeMethod('openAppSettings');
}
