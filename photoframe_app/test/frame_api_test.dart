import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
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
