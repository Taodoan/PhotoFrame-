import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class FrameUnauthorizedException implements Exception {
  final String message;
  const FrameUnauthorizedException([
    this.message =
        'Khung ảnh đã khóa bảo mật. Hãy giữ nút BOOT 3 giây trên khung để mở QR rồi quét kết nối!',
  ]);

  @override
  String toString() => message;
}

class FrameApiException implements Exception {
  final String message;
  final bool isConnectionError;

  const FrameApiException(this.message, {this.isConnectionError = false});

  @override
  String toString() => message;
}

class PhotoItem {
  final String name;
  final int size;
  final bool active;
  final bool anim;

  PhotoItem({
    required this.name,
    required this.size,
    required this.active,
    this.anim = false,
  });

  factory PhotoItem.fromJson(Map<String, dynamic> j) {
    final name = (j['name'] ?? '').toString();
    return PhotoItem(
      name: name,
      size: (j['size'] ?? 0) as int,
      active: (j['active'] ?? false) as bool,
      anim: (j['anim'] == true) || name.endsWith('.pfa'),
    );
  }
}

class RemoteFrameStatus {
  final bool enabled;
  final bool hasToken;
  final String tokenMask;
  final String chatId;
  final String status;

  const RemoteFrameStatus({
    required this.enabled,
    required this.hasToken,
    required this.tokenMask,
    required this.chatId,
    required this.status,
  });

  factory RemoteFrameStatus.fromJson(Map<String, dynamic> j) =>
      RemoteFrameStatus(
        enabled: (j['enabled'] ?? false) as bool,
        hasToken: (j['hasToken'] ?? false) as bool,
        tokenMask: (j['tokenMask'] ?? '').toString(),
        chatId: (j['chatId'] ?? '').toString(),
        status: (j['status'] ?? '').toString(),
      );
}

class GalleryData {
  final int total;
  final int used;
  final int brightness;
  final bool slideshow;
  final int slideSec;
  final bool slideRandom;
  final bool staConnected;
  final String apSsid;
  final String staSsid;
  final String staIp;
  final List<PhotoItem> items;

  GalleryData({
    required this.total,
    required this.used,
    required this.brightness,
    required this.slideshow,
    required this.slideSec,
    required this.slideRandom,
    required this.staConnected,
    required this.apSsid,
    required this.staSsid,
    required this.staIp,
    required this.items,
  });

  factory GalleryData.fromJson(Map<String, dynamic> j) => GalleryData(
        total: (j['total'] ?? 1) as int,
        used: (j['used'] ?? 0) as int,
        brightness: (j['brightness'] ?? 80) as int,
        slideshow: (j['slideshow'] ?? false) as bool,
        slideSec: (j['slideSec'] ?? 5) as int,
        slideRandom: (j['slideRandom'] ?? false) as bool,
        staConnected: (j['staConnected'] ?? false) as bool,
        apSsid: (j['apSsid'] ?? 'ESP32S2_Frame') as String,
        staSsid: (j['staSsid'] ?? '') as String,
        staIp: (j['staIp'] ?? '') as String,
        items: ((j['items'] ?? []) as List)
            .map((e) => PhotoItem.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}

class FrameApiService {
  static const _prefKeyDeviceKey = 'pf_device_key';
  static const _prefKeyHost = 'pf_frame_host';

  final http.Client _client;

  String host = 'photoframe.local';
  String deviceKey = '';

  // Bộ đệm RAM & hàng đợi tuần tự (chỉ tải từng ảnh 1 để ESP32-S2 không bao giờ nghẽn socket)
  final Map<String, Uint8List> _thumbCache = {};
  Future<void> _serialQueue = Future.value();

  FrameApiService({http.Client? client}) : _client = client ?? http.Client();

  void dispose() {
    _client.close();
  }

  void clearCache() {
    _thumbCache.clear();
  }

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    host = prefs.getString(_prefKeyHost) ?? 'photoframe.local';
    var key = prefs.getString(_prefKeyDeviceKey);
    if (key == null || key.length < 16) {
      key = _generateRandomKey();
      await prefs.setString(_prefKeyDeviceKey, key);
    }
    deviceKey = key;
  }

  Future<void> setHost(String newHost) async {
    final cleaned = newHost
        .trim()
        .replaceAll('http://', '')
        .replaceAll('https://', '')
        .replaceAll('/', '');
    if (cleaned.isEmpty) return;
    if (cleaned != host) {
      _thumbCache.clear();
    }
    host = cleaned;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefKeyHost, host);
  }

  String _generateRandomKey() {
    const chars =
        'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
    final rnd = Random.secure();
    return List.generate(24, (_) => chars[rnd.nextInt(chars.length)]).join();
  }

  Map<String, String> get _headers => {
        'X-Frame-Key': deviceKey,
        'Connection': 'close',
      };

  Uri _uri(String path, [Map<String, String>? query]) {
    return Uri.http(host, path, query);
  }

  Exception _mapError(Object e, [String? targetHost]) {
    if (e is FrameUnauthorizedException || e is FrameApiException) {
      return e as Exception;
    }
    final h = targetHost ?? host;
    if (e is TimeoutException) {
      return FrameApiException(
        'Quá thời gian phản hồi từ khung ảnh ($h). Vui lòng kiểm tra nguồn hoặc Wi-Fi.',
        isConnectionError: true,
      );
    }
    if (e is FormatException) {
      return const FrameApiException('Dữ liệu phản hồi từ khung ảnh không hợp lệ.');
    }
    return FrameApiException(
      'Mất kết nối tới khung ảnh ($h). Vui lòng kiểm tra nguồn điện hoặc mạng Wi-Fi.',
      isConnectionError: true,
    );
  }

  String _decodeBody(http.Response res) {
    return utf8.decode(res.bodyBytes, allowMalformed: true).trim();
  }

  void _checkResponseStatus(http.Response res) {
    if (res.statusCode == 401) {
      throw const FrameUnauthorizedException();
    }
    if (res.statusCode != 200) {
      final msg = _decodeBody(res);
      throw FrameApiException(msg.isNotEmpty ? msg : 'Lỗi HTTP ${res.statusCode}');
    }
  }

  Future<Uint8List> fetchPhotoThumb(String name, int size) {
    final cacheKey = '$name:$size';
    final cached = _thumbCache[cacheKey];
    if (cached != null) return Future.value(cached);

    final completer = Completer<Uint8List>();
    _serialQueue = _serialQueue.then((_) async {
      final hit = _thumbCache[cacheKey];
      if (hit != null) {
        completer.complete(hit);
        return;
      }
      try {
        final res = await _client
            .get(
              _uri('/photo', {'name': name, 'v': size.toString()}),
              headers: _headers,
            )
            .timeout(const Duration(seconds: 6));
        if (res.statusCode == 401) {
          completer.completeError(const FrameUnauthorizedException());
        } else if (res.statusCode == 200 && res.bodyBytes.isNotEmpty) {
          _thumbCache[cacheKey] = res.bodyBytes;
          completer.complete(res.bodyBytes);
        } else {
          completer.completeError(
            FrameApiException('Lỗi tải ảnh thu nhỏ (HTTP ${res.statusCode})'),
          );
        }
      } catch (e) {
        completer.completeError(_mapError(e));
      }
    });
    return completer.future;
  }

  Future<String> pairWithPin(String targetIp, String pin) async {
    await setHost(targetIp);
    try {
      final res = await _client
          .post(
            _uri('/api/pair'),
            headers: {'Connection': 'close'},
            body: {'pin': pin, 'deviceKey': deviceKey},
          )
          .timeout(const Duration(seconds: 6));
      if (res.statusCode == 200) {
        return 'OK';
      }
      final body = _decodeBody(res);
      throw FrameApiException(
        body.isNotEmpty ? body : 'Ghép đôi thất bại (HTTP ${res.statusCode})',
      );
    } catch (e) {
      throw _mapError(e, targetIp);
    }
  }

  Future<GalleryData> _fetchGalleryFromHost(String targetHost) async {
    try {
      final res = await _client
          .get(Uri.http(targetHost, '/api/gallery'), headers: _headers)
          .timeout(const Duration(seconds: 4));
      _checkResponseStatus(res);
      final data = GalleryData.fromJson(
        jsonDecode(_decodeBody(res)) as Map<String, dynamic>,
      );
      // Nếu khung đang nối Wi-Fi nhà có IP cụ thể, lưu IP LAN để gọi siêu nhanh (tránh trễ phân giải mDNS trên Android)
      if (data.staConnected &&
          data.staIp.isNotEmpty &&
          targetHost == 'photoframe.local') {
        await setHost(data.staIp);
      } else if (targetHost != host) {
        await setHost(targetHost);
      }
      return data;
    } catch (e) {
      throw _mapError(e, targetHost);
    }
  }

  Future<GalleryData> fetchGallery() async {
    try {
      return await _fetchGalleryFromHost(host);
    } on FrameUnauthorizedException {
      rethrow;
    } catch (firstErr) {
      // Tự động dò dự phòng: nếu IP cũ đổi thì thử photoframe.local rồi tới 192.168.4.1 (AP)
      final fallbacks = <String>['photoframe.local', '192.168.4.1']
          .where((h) => h != host)
          .toList();
      for (final fb in fallbacks) {
        try {
          return await _fetchGalleryFromHost(fb);
        } on FrameUnauthorizedException {
          await setHost(fb);
          rethrow;
        } catch (_) {
          // Tiếp tục thử địa chỉ dự phòng tiếp theo
        }
      }
      throw _mapError(firstErr, host);
    }
  }

  Future<String> uploadPhoto(
    Uint8List mediaBytes, {
    String filename = 'photo.jpg',
  }) async {
    try {
      final req = http.MultipartRequest(
        'POST',
        _uri('/upload', {'key': deviceKey}),
      );
      req.headers.addAll(_headers);
      req.files.add(http.MultipartFile.fromBytes(
        'image',
        mediaBytes,
        filename: filename,
      ));
      final streamed =
          await _client.send(req).timeout(const Duration(seconds: 16));
      final res = await http.Response.fromStream(
        streamed,
      ).timeout(const Duration(seconds: 5));
      _checkResponseStatus(res);
      return _decodeBody(res);
    } catch (e) {
      throw _mapError(e);
    }
  }

  Future<void> selectPhoto(String name) async {
    try {
      final res = await _client
          .post(_uri('/api/select', {'name': name}), headers: _headers)
          .timeout(const Duration(seconds: 4));
      _checkResponseStatus(res);
    } catch (e) {
      throw _mapError(e);
    }
  }

  Future<void> deletePhoto(String name) async {
    _thumbCache.removeWhere((k, _) => k.startsWith('$name:'));
    try {
      final res = await _client
          .post(_uri('/api/delete', {'name': name}), headers: _headers)
          .timeout(const Duration(seconds: 4));
      _checkResponseStatus(res);
    } catch (e) {
      throw _mapError(e);
    }
  }

  Future<void> setBrightness(int val, {bool save = false}) async {
    try {
      final res = await _client
          .post(
            _uri('/api/brightness', {
              'val': val.toString(),
              'save': save ? '1' : '0',
            }),
            headers: _headers,
          )
          .timeout(const Duration(seconds: 3));
      _checkResponseStatus(res);
    } catch (e) {
      throw _mapError(e);
    }
  }

  Future<void> setSlideshow({bool? state, int? sec, bool? random}) async {
    final q = <String, String>{};
    if (state != null) q['state'] = state ? '1' : '0';
    if (sec != null) q['sec'] = sec.toString();
    if (random != null) q['random'] = random ? '1' : '0';

    try {
      final res = await _client
          .post(_uri('/api/slideshow', q), headers: _headers)
          .timeout(const Duration(seconds: 4));
      _checkResponseStatus(res);
    } catch (e) {
      throw _mapError(e);
    }
  }

  Future<List<Map<String, dynamic>>> scanWifi() async {
    try {
      final res = await _client
          .get(_uri('/api/wifi/scan'), headers: _headers)
          .timeout(const Duration(seconds: 12));
      _checkResponseStatus(res);
      return (jsonDecode(_decodeBody(res)) as List)
          .cast<Map<String, dynamic>>();
    } catch (e) {
      throw _mapError(e);
    }
  }

  Future<void> saveWifi(String ssid, String pass) async {
    try {
      final res = await _client
          .post(
            _uri('/api/wifi/save'),
            headers: _headers,
            body: {'ssid': ssid, 'pass': pass},
          )
          .timeout(const Duration(seconds: 6));
      _checkResponseStatus(res);
      // Khung sẽ tắt AP để chuyển sang mạng LAN nhà -> ưu tiên dò photoframe.local
      await setHost('photoframe.local');
    } catch (e) {
      throw _mapError(e);
    }
  }

  Future<void> clearWifi() async {
    try {
      final res = await _client
          .post(_uri('/api/wifi/clear'), headers: _headers)
          .timeout(const Duration(seconds: 4));
      _checkResponseStatus(res);
      await setHost('192.168.4.1');
    } catch (e) {
      throw _mapError(e);
    }
  }

  Future<void> triggerFrameQr(String mode) async {
    try {
      final res = await _client
          .post(_uri('/api/qr', {'mode': mode}), headers: _headers)
          .timeout(const Duration(seconds: 4));
      _checkResponseStatus(res);
    } catch (e) {
      throw _mapError(e);
    }
  }

  Future<RemoteFrameStatus> fetchRemoteConfig() async {
    try {
      final res = await _client
          .get(_uri('/api/remote'), headers: _headers)
          .timeout(const Duration(seconds: 4));
      _checkResponseStatus(res);
      return RemoteFrameStatus.fromJson(
        jsonDecode(_decodeBody(res)) as Map<String, dynamic>,
      );
    } catch (e) {
      throw _mapError(e);
    }
  }

  Future<void> saveRemoteConfig({
    required bool enabled,
    String? token,
    required String chatId,
    bool clear = false,
  }) async {
    final body = <String, String>{
      'enabled': enabled ? '1' : '0',
      'chatId': chatId.trim(),
      if (token != null && token.trim().isNotEmpty) 'token': token.trim(),
      if (clear) 'clear': '1',
    };
    try {
      final res = await _client
          .post(_uri('/api/remote/save'), headers: _headers, body: body)
          .timeout(const Duration(seconds: 6));
      _checkResponseStatus(res);
    } catch (e) {
      throw _mapError(e);
    }
  }

  Future<void> triggerRemoteCheckNow() async {
    try {
      final res = await _client
          .post(_uri('/api/remote/check'), headers: _headers)
          .timeout(const Duration(seconds: 5));
      _checkResponseStatus(res);
    } catch (e) {
      throw _mapError(e);
    }
  }
}
