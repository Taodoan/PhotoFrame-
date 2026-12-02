import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class WifiQrCredentials {
  final String ssid;
  final String password;

  const WifiQrCredentials({required this.ssid, required this.password});
}

class WifiConnector {
  static const MethodChannel _channel = MethodChannel(
    'com.minhc.photoframe_studio/wifi',
  );

  bool get isSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static WifiQrCredentials? parseWifiQr(String raw) {
    if (!raw.startsWith('WIFI:')) return null;
    final body = raw.substring(5);

    String extractField(String prefix) {
      final pattern = RegExp('(?:^|;)$prefix((?:\\\\.|[^;])*)');
      final match = pattern.firstMatch(body);
      if (match == null) return '';
      final val = match.group(1) ?? '';
      return val.replaceAllMapped(RegExp(r'\\(.)'), (m) => m.group(1)!);
    }

    final ssid = extractField('S:');
    final pass = extractField('P:');
    if (ssid.isEmpty) return null;
    return WifiQrCredentials(ssid: ssid, password: pass);
  }

  Future<bool> connectToAp({
    required String ssid,
    required String password,
    int timeoutMs = 22000,
  }) async {
    if (!isSupported || ssid.trim().isEmpty) return false;
    try {
      final ok = await _channel.invokeMethod<bool>('connectAp', {
        'ssid': ssid.trim(),
        'password': password,
        'timeoutMs': timeoutMs,
      });
      return ok ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> unbindAp() async {
    if (!isSupported) return;
    try {
      await _channel.invokeMethod<bool>('unbindAp');
    } catch (_) {}
  }

  Future<({String name, Uint8List bytes})?> pickFirmwareBinFile() async {
    if (!isSupported) return null;
    final res = await _channel.invokeMapMethod<String, dynamic>('pickBinFile');
    if (res == null) return null;
    final name = (res['name'] ?? 'firmware.bin').toString();
    final raw = res['bytes'];
    if (raw is Uint8List) {
      return (name: name, bytes: raw);
    }
    return null;
  }
}
