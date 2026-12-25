import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:photoframe_studio/l10n/app_strings.dart';
import 'package:photoframe_studio/services/frame_api.dart';
import 'package:photoframe_studio/services/telegram_relay.dart';
import 'package:photoframe_studio/services/wifi_connector.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('FrameApiService', () {
    test('falls back from stale IP -> photoframe.local and parses .pfa anim item', () async {
      SharedPreferences.setMockInitialValues({'pf_frame_host': '192.168.1.99'});

      final visitedHosts = <String>[];
      final client = MockClient((req) async {
        visitedHosts.add(req.url.host);
        if (req.url.host == '192.168.1.99') {
          throw http.ClientException('Unreachable old IP');
        }
        if (req.url.host == 'photoframe.local' &&
            req.url.path == '/api/gallery') {
          return http.Response(
            jsonEncode({
              'total': 1500000,
              'used': 95000,
              'brightness': 75,
              'slideshow': false,
              'slideSec': 5,
              'slideRandom': false,
              'staConnected': true,
              'apSsid': 'Frame_ABCD',
              'staSsid': 'HomeWiFi',
              'staIp': '192.168.1.150',
              'items': [
                {
                  'name': '/photo_001.pfa',
                  'size': 88400,
                  'active': true,
                  'anim': true,
                },
              ],
            }),
            200,
          );
        }
        return http.Response('Not found', 404);
      });

      final api = FrameApiService(client: client);
      await api.init();

      final gallery = await api.fetchGallery();
      expect(visitedHosts, ['192.168.1.99', 'photoframe.local']);
      expect(api.host, '192.168.1.150');
      expect(gallery.items.first.anim, isTrue);
    });

    test('throws FrameUnauthorizedException immediately on 401 across endpoints', () async {
      SharedPreferences.setMockInitialValues({'pf_frame_host': '192.168.4.1'});

      int calls = 0;
      final client = MockClient((req) async {
        calls++;
        return http.Response('Unauthorized: Pair via QR first', 401);
      });

      final api = FrameApiService(client: client);
      await api.init();

      await expectLater(
        api.fetchGallery(),
        throwsA(isA<FrameUnauthorizedException>()),
      );
      expect(calls, 1);

      await expectLater(
        api.uploadPhoto(Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xFF, 0xD9])),
        throwsA(isA<FrameUnauthorizedException>()),
      );
    });

    test(
      'decodes UTF-8 Vietnamese response cleanly even when ESP32 omits charset in Content-Type',
      () async {
        SharedPreferences.setMockInitialValues({'pf_frame_host': '192.168.4.1'});
        const expected = 'Đã lưu ảnh động thành công: photo_006.pfa';

        final client = MockClient((req) async {
          if (req.url.path == '/upload') {
            return http.Response.bytes(
              utf8.encode(expected),
              200,
              headers: {'content-type': 'text/plain'},
            );
          }
          return http.Response('Not found', 404);
        });

        final api = FrameApiService(client: client);
        await api.init();

        final msg = await api.uploadPhoto(
          Uint8List.fromList([0x50, 0x46, 0x41, 0x31]),
          filename: 'anim.pfa',
        );
        expect(msg, expected);
      },
    );

    test('parses Phase 2 gallery fields and posts /api/settings + validates & uploads /api/ota', () async {
      SharedPreferences.setMockInitialValues({'pf_frame_host': '192.168.1.50'});
      String? postedRot;
      String? postedNight;
      bool otaHit = false;

      final client = MockClient((req) async {
        if (req.url.path == '/api/gallery') {
          return http.Response(
            jsonEncode({
              'total': 1500000,
              'used': 50000,
              'brightness': 80,
              'slideshow': false,
              'slideSec': 5,
              'slideRandom': false,
              'fwVersion': '2.2.0',
              'rotation': 180,
              'nightMode': true,
              'nightStartMin': 1380,
              'nightEndMin': 390,
              'nightBright': 5,
              'nightActive': true,
              'clockOverlay': true,
              'ntpSynced': true,
              'timeStr': '23:15',
              'staConnected': true,
              'apSsid': 'Frame_1234',
              'staSsid': 'MyHome',
              'staIp': '192.168.1.50',
              'items': [],
            }),
            200,
          );
        }
        if (req.url.path == '/api/settings') {
          postedRot = req.bodyFields['rot'];
          postedNight = req.bodyFields['night'];
          return http.Response('{"status":"ok"}', 200);
        }
        if (req.url.path == '/api/ota') {
          otaHit = true;
          return http.Response.bytes(
            utf8.encode('Cập nhật OTA thành công!'),
            200,
            headers: {'content-type': 'text/plain; charset=utf-8'},
          );
        }
        return http.Response('Not found', 404);
      });

      final api = FrameApiService(client: client);
      await api.init();

      final g = await api.fetchGallery();
      expect(g.fwVersion, '2.2.0');
      expect(g.rotation, 180);
      expect(g.nightMode, isTrue);
      expect(g.nightBright, 5);
      expect(g.clockOverlay, isTrue);
      expect(g.ntpSynced, isTrue);
      expect(g.timeStr, '23:15');

      await api.saveDisplayAndNightSettings(rotation: 90, nightMode: true);
      expect(postedRot, '90');
      expect(postedNight, '1');

      // Từ chối file .bin không có header 0xE9
      await expectLater(
        api.uploadOtaFirmware(Uint8List(512)),
        throwsA(isA<FrameApiException>()),
      );

      // Cho phép file .bin có header 0xE9 hợp lệ
      final fakeFw = Uint8List(512)..[0] = 0xE9;
      double? lastProg;
      final otaMsg = await api.uploadOtaFirmware(
        fakeFw,
        onProgress: (p) => lastProg = p,
      );
      expect(otaHit, isTrue);
      expect(lastProg, 1.0);
      expect(otaMsg, 'Cập nhật OTA thành công!');
    });

    test('parses Phase 3 keychain battery & GPIO3 slide switch fields and posts pwrSwitch', () async {
      SharedPreferences.setMockInitialValues({'pf_frame_host': '192.168.1.50'});
      String? postedPwrSwitch;

      final client = MockClient((req) async {
        if (req.url.path == '/api/gallery') {
          return http.Response(
            jsonEncode({
              'total': 1500000,
              'used': 60000,
              'brightness': 80,
              'slideshow': false,
              'slideSec': 5,
              'slideRandom': false,
              'fwVersion': '2.3.0',
              'batConnected': true,
              'batMv': 3925,
              'batPct': 67,
              'pwrSwitch': true,
              'pwrPinLow': true,
              'staConnected': true,
              'apSsid': 'Frame_1234',
              'staSsid': 'MyHome',
              'staIp': '192.168.1.50',
              'items': [],
            }),
            200,
          );
        }
        if (req.url.path == '/api/settings') {
          postedPwrSwitch = req.bodyFields['pwrSwitch'];
          return http.Response('{"status":"ok"}', 200);
        }
        return http.Response('Not found', 404);
      });

      final api = FrameApiService(client: client);
      await api.init();

      final g = await api.fetchGallery();
      expect(g.fwVersion, '2.3.0');
      expect(g.batConnected, isTrue);
      expect(g.batMv, 3925);
      expect(g.batPct, 67);
      expect(g.pwrSwitch, isTrue);
      expect(g.pwrPinLow, isTrue);

      await api.saveDisplayAndNightSettings(pwrSwitch: true);
      expect(postedPwrSwitch, '1');
    });

    test('parses Phase 4 Eco Mode & battery calibration, emits upload progress & handles 429 lockout', () async {
      SharedPreferences.setMockInitialValues({'pf_frame_host': '192.168.1.50'});
      String? postedEcoMode;
      String? postedEcoMin;
      String? postedBatCalMv;
      bool return429 = false;

      final client = MockClient((req) async {
        if (return429) {
          return http.Response('Tam khoa bao mat 120s!', 429);
        }
        if (req.url.path == '/api/gallery') {
          return http.Response(
            jsonEncode({
              'total': 1500000,
              'used': 60000,
              'brightness': 80,
              'slideshow': false,
              'slideSec': 5,
              'slideRandom': false,
              'fwVersion': '2.4.0',
              'batConnected': true,
              'batMv': 3925,
              'batPinMv': 1950,
              'batRatio': 2.0128,
              'batPct': 67,
              'pwrSwitch': true,
              'pwrPinLow': true,
              'ecoMode': true,
              'ecoMin': 10,
              'staConnected': true,
              'apSsid': 'Frame_1234',
              'staSsid': 'MyHome',
              'staIp': '192.168.1.50',
              'items': [],
            }),
            200,
          );
        }
        if (req.url.path == '/api/settings') {
          postedEcoMode = req.bodyFields['ecoMode'];
          postedEcoMin = req.bodyFields['ecoMin'];
          postedBatCalMv = req.bodyFields['batCalMv'];
          return http.Response('{"status":"ok"}', 200);
        }
        if (req.url.path == '/upload') {
          return http.Response('Uploaded OK', 200);
        }
        return http.Response('Not found', 404);
      });

      final api = FrameApiService(client: client);
      await api.init();

      final g = await api.fetchGallery();
      expect(g.fwVersion, '2.4.0');
      expect(g.batPinMv, 1950);
      expect(g.batRatio, closeTo(2.0128, 0.0001));
      expect(g.ecoMode, isTrue);
      expect(g.ecoMin, 10);

      await api.saveDisplayAndNightSettings(
        ecoMode: true,
        ecoMin: 15,
        batCalMv: 3980,
      );
      expect(postedEcoMode, '1');
      expect(postedEcoMin, '15');
      expect(postedBatCalMv, '3980');

      double? lastProg;
      final upMsg = await api.uploadPhoto(
        Uint8List.fromList([0xFF, 0xD8, 0xFF, 0x00, 0xFF, 0xD9]),
        filename: 'test.jpg',
        onProgress: (p) => lastProg = p,
      );
      expect(upMsg, 'Uploaded OK');
      expect(lastProg, 1.0);

      return429 = true;
      await expectLater(
        api.fetchGallery(),
        throwsA(isA<FrameApiException>()),
      );
    });

    test('parses v2.5.0 lang & activeAlbumId, posts /api/settings lang & /api/qr wifi', () async {
      SharedPreferences.setMockInitialValues({'pf_frame_host': '192.168.1.50'});
      String? postedLang;
      String? qrMode;

      final client = MockClient((req) async {
        if (req.url.path == '/api/gallery') {
          return http.Response(
            jsonEncode({
              'total': 1500000,
              'used': 60000,
              'brightness': 80,
              'slideshow': true,
              'slideSec': 10,
              'slideRandom': true,
              'fwVersion': '2.5.0',
              'lang': 'en',
              'activeAlbumId': 'alb_trip',
              'staConnected': true,
              'apSsid': 'Frame_1234',
              'staSsid': 'MyHome',
              'staIp': '192.168.1.50',
              'items': [],
            }),
            200,
          );
        }
        if (req.url.path == '/api/settings') {
          postedLang = req.bodyFields['lang'];
          return http.Response('{"status":"ok"}', 200);
        }
        if (req.url.path == '/api/qr') {
          qrMode = req.url.queryParameters['mode'];
          return http.Response('{"status":"ok"}', 200);
        }
        return http.Response('Not found', 404);
      });

      final api = FrameApiService(client: client);
      await api.init();

      final g = await api.fetchGallery();
      expect(g.fwVersion, '2.5.0');
      expect(g.lang, 'en');
      expect(g.activeAlbumId, 'alb_trip');

      await api.saveDisplayAndNightSettings(lang: 'vi');
      expect(postedLang, 'vi');

      await api.triggerFrameQr('wifi');
      expect(qrMode, 'wifi');

      expect(AppStrings.vi.filterVivid, 'Rực rỡ');
      expect(AppStrings.en.filterVivid, 'Vivid');
      expect(AppStrings.vi.homeWifiTitle, isNot(contains('NHÀ')));
      expect(AppStrings.en.homeWifiTitle, isNot(contains('HOME')));
      expect(
        GalleryData.fromJson({'items': []}).fwVersion,
        '2.5.1',
      );
    });

    test('fetches/saves albums JSON, sends slideshow album param, persists locally & prunes on delete', () async {
      SharedPreferences.setMockInitialValues({'pf_frame_host': '192.168.1.50'});
      String? savedContentType;
      String? savedRawBody;
      Map<String, String>? slideQuery;

      final client = MockClient((req) async {
        if (req.url.path == '/api/albums') {
          return http.Response(
            jsonEncode({
              'activeAlbumId': 'alb_1',
              'albums': [
                {
                  'id': 'alb_1',
                  'name': 'Family',
                  'photos': ['/photo_001.jpg', '/photo_002.jpg'],
                  'slideSec': 10,
                  'random': true,
                },
              ],
            }),
            200,
          );
        }
        if (req.url.path == '/api/albums/save') {
          savedContentType = req.headers['content-type'];
          savedRawBody = req.body;
          final parsed = jsonDecode(req.body) as Map<String, dynamic>;
          return http.Response(jsonEncode(parsed), 200);
        }
        if (req.url.path == '/api/slideshow') {
          slideQuery = req.url.queryParameters;
          return http.Response('{"status":"ok"}', 200);
        }
        if (req.url.path == '/api/delete') {
          return http.Response('{"status":"ok"}', 200);
        }
        return http.Response('Not found', 404);
      });

      final api = FrameApiService(client: client);
      await api.init();

      final fetched = await api.fetchAlbums();
      expect(fetched.activeAlbumId, 'alb_1');
      expect(fetched.albums.single.photos, ['/photo_001.jpg', '/photo_002.jpg']);
      expect(fetched.albums.single.slideSec, 10);
      expect(fetched.albums.single.random, isTrue);

      final local = await api.loadLocalAlbums();
      expect(local.albums.single.name, 'Family');

      final updated = fetched.prunePhoto('/photo_001.jpg');
      expect(updated.albums.single.photos, ['/photo_002.jpg']);

      final canonical = await api.saveAlbums(updated);
      expect(savedContentType, contains('application/json'));
      expect(savedRawBody, isNotNull);
      expect(canonical.albums.single.photos, ['/photo_002.jpg']);

      await api.setSlideshow(state: true, sec: 30, random: false, album: 'alb_1');
      expect(slideQuery, {
        'state': '1',
        'sec': '30',
        'random': '0',
        'album': 'alb_1',
      });

      // Reset back to all photos
      await api.setSlideshow(album: '');
      expect(slideQuery?['album'], '');
    });

    test('uses disk cache, deduplicates in-flight thumb fetches, prunes on delete & caps at 120 files', () async {
      SharedPreferences.setMockInitialValues({'pf_frame_host': '192.168.1.50'});
      final tempDir = Directory.systemTemp.createTempSync('pf_thumbs_test_');
      addTearDown(() {
        if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
      });

      int httpCalls = 0;
      final client = MockClient((req) async {
        httpCalls++;
        await Future<void>.delayed(const Duration(milliseconds: 25));
        final name = req.url.queryParameters['name'] ?? '';
        return http.Response.bytes(utf8.encode('IMG:$name'), 200);
      });

      final api1 = FrameApiService(client: client, thumbCacheDir: tempDir);
      await api1.init();

      // In-flight dedup: 2 concurrent requests trigger only 1 HTTP call
      final results = await Future.wait([
        api1.fetchPhotoThumb('/photo_001.jpg', 1234),
        api1.fetchPhotoThumb('/photo_001.jpg', 1234),
      ]);
      expect(httpCalls, 1);
      expect(results[0], results[1]);

      // Disk cache hit across a brand-new FrameApiService instance (empty RAM cache)
      final api2 = FrameApiService(client: client, thumbCacheDir: tempDir);
      await api2.init();
      final fromDisk = await api2.fetchPhotoThumb('/photo_001.jpg', 1234);
      expect(httpCalls, 1);
      expect(utf8.decode(fromDisk), 'IMG:/photo_001.jpg');

      // Delete photo prunes disk cache entry
      await api2.deletePhoto('/photo_001.jpg');
      expect(tempDir.listSync().whereType<File>(), isEmpty);

      // Cap total cached files at 120
      for (int i = 0; i < 125; i++) {
        await api2.fetchPhotoThumb('/photo_$i.jpg', 100 + i);
      }
      final cachedFiles = tempDir
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.bin'))
          .toList();
      expect(cachedFiles.length, 120);
    });
  });

  group('TelegramRelayService', () {
    test('detectLatestChatId extracts latest chat id and name from getUpdates', () async {
      SharedPreferences.setMockInitialValues({});
      final client = MockClient((req) async {
        return http.Response(
          jsonEncode({
            'ok': true,
            'result': [
              {
                'update_id': 1001,
                'message': {
                  'chat': {'id': 987654321, 'first_name': 'Minh'},
                  'text': 'hi',
                },
              },
            ],
          }),
          200,
        );
      });

      final tg = TelegramRelayService(client: client);
      final detected = await tg.detectLatestChatId(
        '123456789:AAH_mock_valid_token_string',
      );
      expect(detected.chatId, '987654321');
      expect(detected.title, 'Minh');
    });

    test('falls back to long-polling when immediate queue was cleared by Frame auto-poll', () async {
      SharedPreferences.setMockInitialValues({});
      int callCount = 0;
      bool notifiedWaiting = false;
      final client = MockClient((req) async {
        callCount++;
        if (callCount == 1) {
          expect(req.url.queryParameters['timeout'], '0');
          return http.Response(jsonEncode({'ok': true, 'result': []}), 200);
        }
        expect(req.url.queryParameters['timeout'], '5');
        return http.Response(
          jsonEncode({
            'ok': true,
            'result': [
              {
                'update_id': 1002,
                'message': {
                  'chat': {'id': 555666777, 'first_name': 'Family'},
                  'text': 'hi',
                },
              },
            ],
          }),
          200,
        );
      });

      final tg = TelegramRelayService(client: client);
      final detected = await tg.detectLatestChatId(
        '123456789:AAH_mock_valid_token_string',
        longPollSec: 5,
        onWaitingForMessage: () => notifiedWaiting = true,
      );
      expect(callCount, 2);
      expect(notifiedWaiting, isTrue);
      expect(detected.chatId, '555666777');
    });

    test('extracts primaryChatId cleanly when multiple comma-separated Chat IDs are configured', () async {
      SharedPreferences.setMockInitialValues({});
      String? sentChatId;
      final client = MockClient((req) async {
        sentChatId = req.bodyFields['chat_id'];
        return http.Response('{"ok":true}', 200);
      });

      final tg = TelegramRelayService(client: client);
      await tg.saveLocalCredentials(
        token: '123456789:AAH_mock_valid_token_string',
        targetChatId: '111222333, 444555666',
      );
      expect(tg.primaryChatId, '111222333');
      await tg.sendTextNoteRemotely('Hello');
      expect(sentChatId, '111222333');
    });
  });

  group('WifiConnector.parseWifiQr', () {
    test('parses standard and escaped WIFI QR payloads', () {
      final creds = WifiConnector.parseWifiQr(
        'WIFI:T:WPA;S:Frame_2K9M;P:AB34CD78;;',
      );
      expect(creds, isNotNull);
      expect(creds!.ssid, 'Frame_2K9M');
      expect(creds.password, 'AB34CD78');
    });
  });
}
