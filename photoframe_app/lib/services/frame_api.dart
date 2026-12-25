import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../l10n/app_strings.dart';
import 'thumb_disk_cache.dart';

class FrameUnauthorizedException implements Exception {
  final String message;
  const FrameUnauthorizedException([
    this.message =
        'Khung ảnh đã khóa bảo mật. Hãy nhấn đúp nút BOOT trên khung để vào Menu -> mở QR rồi quét kết nối!',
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

class FrameAlbum {
  final String id;
  final String name;
  final List<String> photos;
  final int slideSec;
  final bool random;

  const FrameAlbum({
    required this.id,
    required this.name,
    this.photos = const [],
    this.slideSec = 5,
    this.random = false,
  });

  FrameAlbum copyWith({
    String? id,
    String? name,
    List<String>? photos,
    int? slideSec,
    bool? random,
  }) {
    return FrameAlbum(
      id: id ?? this.id,
      name: name ?? this.name,
      photos: photos ?? this.photos,
      slideSec: slideSec ?? this.slideSec,
      random: random ?? this.random,
    );
  }

  factory FrameAlbum.fromJson(Map<String, dynamic> j) {
    final rawPhotos = (j['photos'] is List) ? (j['photos'] as List) : const [];
    final seen = <String>{};
    final photos = <String>[];
    for (final p in rawPhotos) {
      final path = p.toString().trim();
      if (path.isNotEmpty && seen.add(path)) {
        photos.add(path);
      }
      if (photos.length >= 64) break;
    }
    final sec = (j['slideSec'] is num) ? (j['slideSec'] as num).toInt() : 5;
    return FrameAlbum(
      id: (j['id'] ?? '').toString().trim(),
      name: (j['name'] ?? '').toString().trim(),
      photos: photos,
      slideSec: const [3, 5, 10, 30, 60, 300].contains(sec) ? sec : 5,
      random: j['random'] == true,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'photos': photos,
        'slideSec': slideSec,
        'random': random,
      };
}

class AlbumsState {
  final String activeAlbumId;
  final List<FrameAlbum> albums;

  const AlbumsState({
    this.activeAlbumId = '',
    this.albums = const [],
  });

  static const empty = AlbumsState();

  factory AlbumsState.fromJson(Map<String, dynamic> j) {
    final rawAlbums = (j['albums'] is List) ? (j['albums'] as List) : const [];
    final albums = <FrameAlbum>[];
    final seenIds = <String>{};
    for (final entry in rawAlbums) {
      if (entry is! Map) continue;
      final album = FrameAlbum.fromJson(Map<String, dynamic>.from(entry));
      if (album.id.isNotEmpty && album.name.isNotEmpty && seenIds.add(album.id)) {
        albums.add(album);
      }
      if (albums.length >= 12) break;
    }
    final rawActive = (j['activeAlbumId'] ?? '').toString().trim();
    final activeId = albums.any((a) => a.id == rawActive) ? rawActive : '';
    return AlbumsState(activeAlbumId: activeId, albums: albums);
  }

  Map<String, dynamic> toJson() => {
        'activeAlbumId': activeAlbumId,
        'albums': albums.map((a) => a.toJson()).toList(),
      };

  String encode() => jsonEncode(toJson());

  static AlbumsState decode(String? raw) {
    if (raw == null || raw.trim().isEmpty) return AlbumsState.empty;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return AlbumsState.fromJson(decoded);
      }
      if (decoded is Map) {
        return AlbumsState.fromJson(Map<String, dynamic>.from(decoded));
      }
    } catch (_) {}
    return AlbumsState.empty;
  }

  AlbumsState prunePhoto(String photoName) {
    bool changed = false;
    final nextAlbums = albums.map((a) {
      if (!a.photos.contains(photoName)) return a;
      changed = true;
      return a.copyWith(photos: a.photos.where((p) => p != photoName).toList());
    }).toList();
    if (!changed) return this;
    return AlbumsState(activeAlbumId: activeAlbumId, albums: nextAlbums);
  }

  AlbumsState pruneMissingPhotos(Set<String> validNames) {
    bool changed = false;
    final nextAlbums = albums.map((a) {
      final filtered = a.photos.where(validNames.contains).toList();
      if (filtered.length == a.photos.length) return a;
      changed = true;
      return a.copyWith(photos: filtered);
    }).toList();
    if (!changed) return this;
    return AlbumsState(activeAlbumId: activeAlbumId, albums: nextAlbums);
  }

  FrameAlbum? findById(String id) {
    for (final a in albums) {
      if (a.id == id) return a;
    }
    return null;
  }
}

class GalleryData {
  final int total;
  final int used;
  final int brightness;
  final bool slideshow;
  final int slideSec;
  final bool slideRandom;
  final String fwVersion;
  final String lang;
  final String activeAlbumId;
  final int rotation;
  final bool nightMode;
  final int nightStartMin;
  final int nightEndMin;
  final int nightBright;
  final bool nightActive;
  final bool clockOverlay;
  final bool ntpSynced;
  final String timeStr;
  final bool batConnected;
  final int batMv;
  final int batPinMv;
  final double batRatio;
  final int batPct;
  final bool pwrSwitch;
  final bool pwrPinLow;
  final bool ecoMode;
  final int ecoMin;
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
    this.fwVersion = '2.5.1',
    this.lang = 'vi',
    this.activeAlbumId = '',
    this.rotation = 0,
    this.nightMode = false,
    this.nightStartMin = 1380,
    this.nightEndMin = 390,
    this.nightBright = 0,
    this.nightActive = false,
    this.clockOverlay = false,
    this.ntpSynced = false,
    this.timeStr = '',
    this.batConnected = false,
    this.batMv = 0,
    this.batPinMv = 0,
    this.batRatio = 2.0128,
    this.batPct = 0,
    this.pwrSwitch = false,
    this.pwrPinLow = false,
    this.ecoMode = false,
    this.ecoMin = 5,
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
        fwVersion: (j['fwVersion'] ?? '2.5.1').toString(),
        lang: (j['lang']?.toString() == 'en') ? 'en' : 'vi',
        activeAlbumId: (j['activeAlbumId'] ?? '').toString(),
        rotation: (j['rotation'] ?? 0) as int,
        nightMode: (j['nightMode'] ?? false) as bool,
        nightStartMin: (j['nightStartMin'] ?? 1380) as int,
        nightEndMin: (j['nightEndMin'] ?? 390) as int,
        nightBright: (j['nightBright'] ?? 0) as int,
        nightActive: (j['nightActive'] ?? false) as bool,
        clockOverlay: (j['clockOverlay'] ?? false) as bool,
        ntpSynced: (j['ntpSynced'] ?? false) as bool,
        timeStr: (j['timeStr'] ?? '').toString(),
        batConnected: (j['batConnected'] ?? false) as bool,
        batMv: (j['batMv'] ?? 0) as int,
        batPinMv: (j['batPinMv'] ?? 0) as int,
        batRatio: ((j['batRatio'] ?? 2.0128) as num).toDouble(),
        batPct: (j['batPct'] ?? 0) as int,
        pwrSwitch: (j['pwrSwitch'] ?? false) as bool,
        pwrPinLow: (j['pwrPinLow'] ?? false) as bool,
        ecoMode: (j['ecoMode'] ?? false) as bool,
        ecoMin: (j['ecoMin'] ?? 5) as int,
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
  static const prefKeyAlbums = 'pf_albums_v1';
  static const _maxRamThumbs = 120;

  final http.Client _client;
  final ThumbDiskCache _diskCache;
  AppStrings s;

  String host = 'photoframe.local';
  String deviceKey = '';

  // Bộ đệm RAM -> Disk -> dedup in-flight -> hàng đợi HTTP tuần tự cho ESP32-S2
  final Map<String, Uint8List> _thumbCache = {};
  final Map<String, Future<Uint8List>> _inFlightThumbs = {};
  Future<void> _serialQueue = Future.value();

  FrameApiService({
    http.Client? client,
    this.s = AppStrings.vi,
    Object? thumbCacheDir,
  })  : _client = client ?? http.Client(),
        _diskCache = ThumbDiskCache(directory: thumbCacheDir, maxEntries: 120);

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
        s.frameTimeout(h),
        isConnectionError: true,
      );
    }
    if (e is FormatException) {
      return FrameApiException(s.invalidResponseFormat);
    }
    return FrameApiException(
      s.frameDisconnectedDetail(h),
      isConnectionError: true,
    );
  }

  String _decodeBody(http.Response res) {
    return utf8.decode(res.bodyBytes, allowMalformed: true).trim();
  }

  void _checkResponseStatus(http.Response res) {
    if (res.statusCode == 401) {
      throw FrameUnauthorizedException(s.unauthorizedDefaultMsg);
    }
    if (res.statusCode != 200) {
      final msg = _decodeBody(res);
      throw FrameApiException(msg.isNotEmpty ? msg : s.httpError(res.statusCode));
    }
  }

  void _putRamThumb(String key, Uint8List bytes) {
    _thumbCache.remove(key);
    _thumbCache[key] = bytes;
    while (_thumbCache.length > _maxRamThumbs) {
      _thumbCache.remove(_thumbCache.keys.first);
    }
  }

  Future<Uint8List> fetchPhotoThumb(String name, int size) {
    final targetHost = host;
    final cacheKey = ThumbDiskCache.sanitizeKey(targetHost, name, size);
    // 1. RAM cache
    final ramHit = _thumbCache[cacheKey];
    if (ramHit != null) return Future.value(ramHit);

    // 3. In-flight dedup map
    final existing = _inFlightThumbs[cacheKey];
    if (existing != null) return existing;

    final future = _loadThumbWithDiskAndQueue(targetHost, cacheKey, name, size);
    _inFlightThumbs[cacheKey] = future;
    return future;
  }

  Future<Uint8List> _loadThumbWithDiskAndQueue(
    String targetHost,
    String cacheKey,
    String name,
    int size,
  ) async {
    try {
      // 2. Persistent disk cache
      final diskHit = await _diskCache.read(targetHost, name, size);
      if (diskHit != null && diskHit.isNotEmpty) {
        _putRamThumb(cacheKey, diskHit);
        return diskHit;
      }

      // 4. Serialized HTTP queue for ESP32-S2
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
                Uri.http(targetHost, '/photo', {'name': name, 'v': size.toString()}),
                headers: _headers,
              )
              .timeout(const Duration(seconds: 6));
          if (res.statusCode == 401) {
            completer.completeError(
              FrameUnauthorizedException(s.unauthorizedDefaultMsg),
            );
          } else if (res.statusCode == 200 && res.bodyBytes.isNotEmpty) {
            _putRamThumb(cacheKey, res.bodyBytes);
            await _diskCache.write(targetHost, name, size, res.bodyBytes);
            completer.complete(res.bodyBytes);
          } else {
            completer.completeError(
              FrameApiException(s.thumbLoadError(res.statusCode)),
            );
          }
        } catch (e) {
          completer.completeError(_mapError(e, targetHost));
        }
      });
      return await completer.future;
    } finally {
      _inFlightThumbs.remove(cacheKey);
    }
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
        body.isNotEmpty ? body : s.pairFailedHttp(res.statusCode),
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
      // Nếu khung đang nối Wi-Fi có IP cụ thể, lưu IP LAN để gọi siêu nhanh (tránh trễ phân giải mDNS trên Android)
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
    void Function(double progress)? onProgress,
  }) async {
    try {
      final req = _ProgressMultipartRequest(
        'POST',
        _uri('/upload', {'key': deviceKey}),
        onProgress: onProgress,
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
    final prefix = ThumbDiskCache.sanitizeKey(host, name, 0);
    final basePrefix = prefix.substring(0, prefix.length - 1);
    _thumbCache.removeWhere((k, _) => k.startsWith(basePrefix));
    await _diskCache.deleteForPhoto(host, name);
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

  Future<void> setSlideshow({
    bool? state,
    int? sec,
    bool? random,
    String? album,
  }) async {
    final q = <String, String>{};
    if (state != null) q['state'] = state ? '1' : '0';
    if (sec != null) q['sec'] = sec.toString();
    if (random != null) q['random'] = random ? '1' : '0';
    if (album != null) q['album'] = album;

    try {
      final res = await _client
          .post(_uri('/api/slideshow', q), headers: _headers)
          .timeout(const Duration(seconds: 4));
      _checkResponseStatus(res);
    } catch (e) {
      throw _mapError(e);
    }
  }

  Future<AlbumsState> loadLocalAlbums() async {
    final prefs = await SharedPreferences.getInstance();
    return AlbumsState.decode(prefs.getString(prefKeyAlbums));
  }

  Future<void> saveLocalAlbums(AlbumsState state) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(prefKeyAlbums, state.encode());
  }

  Future<AlbumsState> fetchAlbums() async {
    try {
      final res = await _client
          .get(_uri('/api/albums'), headers: _headers)
          .timeout(const Duration(seconds: 4));
      _checkResponseStatus(res);
      final parsed = AlbumsState.fromJson(
        jsonDecode(_decodeBody(res)) as Map<String, dynamic>,
      );
      await saveLocalAlbums(parsed);
      return parsed;
    } catch (e) {
      throw _mapError(e);
    }
  }

  Future<AlbumsState> saveAlbums(AlbumsState state) async {
    await saveLocalAlbums(state);
    try {
      final res = await _client
          .post(
            _uri('/api/albums/save'),
            headers: {
              ..._headers,
              'Content-Type': 'application/json',
            },
            body: state.encode(),
          )
          .timeout(const Duration(seconds: 5));
      _checkResponseStatus(res);
      final body = _decodeBody(res);
      if (body.isNotEmpty) {
        final canonical = AlbumsState.fromJson(
          jsonDecode(body) as Map<String, dynamic>,
        );
        await saveLocalAlbums(canonical);
        return canonical;
      }
      return state;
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

  Future<void> saveDisplayAndNightSettings({
    int? rotation,
    bool? nightMode,
    int? nightStartMin,
    int? nightEndMin,
    int? nightBright,
    bool? clockOverlay,
    bool? pwrSwitch,
    bool? ecoMode,
    int? ecoMin,
    int? batCalMv,
    String? lang,
  }) async {
    final body = <String, String>{
      if (rotation != null) 'rot': rotation.toString(),
      if (nightMode != null) 'night': nightMode ? '1' : '0',
      if (nightStartMin != null) 'nightStartMin': nightStartMin.toString(),
      if (nightEndMin != null) 'nightEndMin': nightEndMin.toString(),
      if (nightBright != null) 'nightBright': nightBright.toString(),
      if (clockOverlay != null) 'clock': clockOverlay ? '1' : '0',
      if (pwrSwitch != null) 'pwrSwitch': pwrSwitch ? '1' : '0',
      if (ecoMode != null) 'ecoMode': ecoMode ? '1' : '0',
      if (ecoMin != null) 'ecoMin': ecoMin.toString(),
      if (batCalMv != null) 'batCalMv': batCalMv.toString(),
      if (lang != null && (lang == 'vi' || lang == 'en')) 'lang': lang,
    };
    try {
      final res = await _client
          .post(_uri('/api/settings'), headers: _headers, body: body)
          .timeout(const Duration(seconds: 5));
      _checkResponseStatus(res);
    } catch (e) {
      throw _mapError(e);
    }
  }

  Future<String> uploadOtaFirmware(
    Uint8List binBytes, {
    String filename = 'firmware.bin',
    void Function(double progress)? onProgress,
  }) async {
    if (binBytes.length < 256 || binBytes[0] != 0xE9) {
      throw FrameApiException(s.invalidOtaBinMsg);
    }
    try {
      final req = _ProgressMultipartRequest(
        'POST',
        _uri('/api/ota', {'key': deviceKey}),
        onProgress: onProgress,
      );
      req.headers.addAll(_headers);
      req.files.add(
        http.MultipartFile.fromBytes('firmware', binBytes, filename: filename),
      );
      final streamed = await _client
          .send(req)
          .timeout(const Duration(seconds: 90));
      final res = await http.Response.fromStream(
        streamed,
      ).timeout(const Duration(seconds: 15));
      _checkResponseStatus(res);
      return _decodeBody(res);
    } catch (e) {
      throw _mapError(e);
    }
  }
}

class _ProgressMultipartRequest extends http.MultipartRequest {
  final void Function(double progress)? onProgress;

  _ProgressMultipartRequest(super.method, super.url, {this.onProgress});

  @override
  http.ByteStream finalize() {
    final byteStream = super.finalize();
    final cb = onProgress;
    if (cb == null) return byteStream;

    final total = contentLength;
    int sent = 0;
    return http.ByteStream(
      byteStream.transform(
        StreamTransformer<List<int>, List<int>>.fromHandlers(
          handleData: (chunk, sink) {
            sent += chunk.length;
            if (total > 0) {
              cb((sent / total).clamp(0.0, 1.0));
            }
            sink.add(chunk);
          },
        ),
      ),
    );
  }
}
