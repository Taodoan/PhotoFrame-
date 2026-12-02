import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:photoframe_studio/utils/image_processor.dart';

void main() {
  group('processPhotoForFrame & Polaroid / Filters / Mini GIF', () {
    test('crops rectangular image to center square and outputs valid 240x240 JPEG', () async {
      final src = img.Image(width: 400, height: 200);
      for (int y = 0; y < 200; y++) {
        for (int x = 0; x < 400; x++) {
          if (x >= 100 && x < 300) {
            src.setPixelRgb(x, y, 0, 220, 0);
          } else {
            src.setPixelRgb(x, y, 220, 0, 0);
          }
        }
      }
      final rawBytes = Uint8List.fromList(img.encodePng(src));

      final outBytes = await processPhotoForFrame(rawBytes, deepBlack: false);

      expect(outBytes[0], 0xFF);
      expect(outBytes[1], 0xD8);
      expect(outBytes[2], 0xFF);
      expect(outBytes[outBytes.length - 2], 0xFF);
      expect(outBytes[outBytes.length - 1], 0xD9);

      final decoded = img.decodeJpg(outBytes)!;
      expect(decoded.width, 240);
      expect(decoded.height, 240);

      final corner = decoded.getPixel(10, 10);
      expect(corner.g, greaterThan(180));
      expect(corner.r, lessThan(40));
    });

    test('applies Polaroid frame while keeping bottom signature strip white under Deep Black', () async {
      final src = img.Image(width: 240, height: 240);
      for (final p in src) {
        p.setRgb(10, 10, 10); // tối mờ <= blackFloor 16
      }
      final rawBytes = Uint8List.fromList(img.encodePng(src));

      final outBytes = await processPhotoForFrame(
        rawBytes,
        deepBlack: true,
        polaroid: true,
      );
      final decoded = img.decodeJpg(outBytes)!;

      // Vùng ảnh bên trong bị Deep Black ép về đen sâu (~0)
      final innerPhoto = decoded.getPixel(120, 100);
      // Dải trắng Polaroid bên dưới (y = 220) vẫn giữ nguyên trắng kem sáng (> 235)
      final polaroidMargin = decoded.getPixel(120, 220);

      expect(innerPhoto.r, lessThanOrEqualTo(4));
      expect(polaroidMargin.r, greaterThan(235));
      expect(polaroidMargin.g, greaterThan(230));
    });

    test('applies B&W color preset accurately', () async {
      final src = img.Image(width: 120, height: 120);
      for (final p in src) {
        p.setRgb(230, 40, 20);
      }
      final rawBytes = Uint8List.fromList(img.encodePng(src));

      final outBytes = await processPhotoForFrame(
        rawBytes,
        deepBlack: false,
        preset: ColorPreset.bw,
      );
      final decoded = img.decodeJpg(outBytes)!;
      final px = decoded.getPixel(60, 60);

      expect((px.r - px.g).abs(), lessThanOrEqualTo(3));
      expect((px.g - px.b).abs(), lessThanOrEqualTo(3));
    });

    test('buildMiniAnimationPfa packs multi-photo sequence into valid PFA1 binary', () async {
      Uint8List makeSolidPng(int r, int g, int b) {
        final im = img.Image(width: 160, height: 160);
        for (final p in im) {
          p.setRgb(r, g, b);
        }
        return Uint8List.fromList(img.encodePng(im));
      }

      final res = await buildMiniAnimationPfa(
        MiniAnimationBuildRequest(
          multiPhotoBytes: [
            makeSolidPng(220, 20, 20),
            makeSolidPng(20, 220, 20),
            makeSolidPng(20, 40, 230),
          ],
          frameDelayMs: 120,
          preset: ColorPreset.vivid,
        ),
      );

      expect(res.previewJpegFrames.length, 3);
      final pfa = res.pfaBytes;
      // Kiểm tra header PFA1 khớp chính xác chuẩn giải mã trên ESP32-S2
      expect(String.fromCharCodes(pfa.sublist(0, 4)), 'PFA1');
      expect(pfa[4], 3);
      final bd = ByteData.sublistView(pfa);
      expect(bd.getUint16(5, Endian.little), 120);

      // Frame 0 bắt đầu tại offset 14 với chữ ký JPEG FF D8 FF (dùng làm thumbnail trên ESP32)
      final f0Len = bd.getUint32(10, Endian.little);
      expect(f0Len, equals(res.previewJpegFrames[0].length));
      expect(pfa[14], 0xFF);
      expect(pfa[15], 0xD8);
      expect(pfa[16], 0xFF);
      expect(pfa.length, lessThan(300 * 1024));
    });

    test('applies EXIF orientation before cropping', () async {
      final src = img.Image(width: 200, height: 200);
      for (int y = 0; y < 200; y++) {
        for (int x = 0; x < 200; x++) {
          if (y < 100) {
            src.setPixelRgb(x, y, 240, 0, 0);
          } else {
            src.setPixelRgb(x, y, 0, 0, 240);
          }
        }
      }
      src.exif.imageIfd.orientation = 6;
      final rawBytes = Uint8List.fromList(img.encodeJpg(src, quality: 95));

      final outBytes = await processPhotoForFrame(rawBytes, deepBlack: false);
      final decoded = img.decodeJpg(outBytes)!;

      expect(decoded.getPixel(30, 120).b, greaterThan(180));
      expect(decoded.getPixel(210, 120).r, greaterThan(180));
    });

    test(
      'buildMiniAnimationPfa filters 8-bit palette animated GIF cleanly without speckle corruption and composites Polaroid overlayRgba240',
      () async {
        // Tạo GIF động 3 frame thực sự (bảng màu indexed 8-bit giống file GIF tải thẳng từ điện thoại)
        final anim = img.Image(width: 120, height: 120);
        for (int f = 0; f < 3; f++) {
          final frame = f == 0
              ? anim
              : img.Image(width: 120, height: 120)..frameDuration = 120;
          for (int y = 0; y < 120; y++) {
            for (int x = 0; x < 120; x++) {
              // Nền kem nhạt + khối màu xanh ở giữa
              if (x >= 35 && x < 85 && y >= 35 && y < 85) {
                frame.setPixelRgb(x, y, 40 + f * 20, 120, 220);
              } else {
                frame.setPixelRgb(x, y, 244, 238, 222);
              }
            }
          }
          if (f > 0) anim.addFrame(frame);
        }
        final gifBytes = Uint8List.fromList(img.encodeGif(anim));

        // Tạo lớp chữ/mực giả lập trên dải trắng Polaroid bên dưới (tọa độ y = 212..218, x = 40..90)
        final overlayRgba = Uint8List(240 * 240 * 4);
        for (int y = 210; y < 220; y++) {
          for (int x = 40; x < 90; x++) {
            final idx = (y * 240 + x) * 4;
            overlayRgba[idx] = 20; // R (mực tối)
            overlayRgba[idx + 1] = 30; // G
            overlayRgba[idx + 2] = 45; // B
            overlayRgba[idx + 3] = 255; // A
          }
        }

        final res = await buildMiniAnimationPfa(
          MiniAnimationBuildRequest(
            animatedFileBytes: gifBytes,
            maxFrames: 3,
            frameDelayMs: 140,
            preset: ColorPreset.bw,
            deepBlack: true,
            polaroid: true,
            overlayRgba240: overlayRgba,
          ),
        );

        expect(res.previewJpegFrames.length, 3);
        for (final jpg in res.previewJpegFrames) {
          final out = img.decodeJpg(jpg)!;
          expect(out.width, 240);
          expect(out.height, 240);

          // Vùng nền trong ảnh sau khi qua bộ lọc Đen Trắng phải đồng nhất mượt, không bị vỡ nhiễu hạt màu
          final bgA = out.getPixel(30, 30);
          final bgB = out.getPixel(34, 30);
          expect((bgA.r - bgA.g).abs(), lessThanOrEqualTo(4));
          expect((bgA.g - bgA.b).abs(), lessThanOrEqualTo(4));
          expect((bgA.r - bgB.r).abs(), lessThanOrEqualTo(6));
          expect(bgA.r, greaterThan(170));

          // Vùng dải giấy Polaroid nơi không có chữ (x = 180, y = 215) vẫn trắng kem
          final paperPx = out.getPixel(180, 215);
          expect(paperPx.r, greaterThan(235));

          // Vùng dải giấy Polaroid nơi đặt chữ overlayRgba240 (x = 65, y = 215) hiện rõ mực tối
          final inkPx = out.getPixel(65, 215);
          expect(inkPx.r, lessThan(60));
          expect(inkPx.g, lessThan(70));
        }
      },
    );

    test(
      'buildMiniAnimationPfa respects zoom & panY framing so tall portrait subjects keep top or bottom region',
      () async {
        Uint8List makeTallPortraitPng() {
          final im = img.Image(width: 120, height: 240);
          for (int y = 0; y < 240; y++) {
            for (int x = 0; x < 120; x++) {
              if (y < 120) {
                im.setPixelRgb(x, y, 230, 30, 30); // Nửa trên Đỏ
              } else {
                im.setPixelRgb(x, y, 30, 60, 235); // Nửa dưới Xanh dương
              }
            }
          }
          return Uint8List.fromList(img.encodePng(im));
        }

        final p1 = makeTallPortraitPng();
        final p2 = makeTallPortraitPng();

        final topRes = await buildMiniAnimationPfa(
          MiniAnimationBuildRequest(
            multiPhotoBytes: [p1, p2],
            deepBlack: false,
            zoom: 1.4,
            panY: -1.0, // Căn phần trên
          ),
        );
        final botRes = await buildMiniAnimationPfa(
          MiniAnimationBuildRequest(
            multiPhotoBytes: [p1, p2],
            deepBlack: false,
            zoom: 1.4,
            panY: 1.0, // Căn phần dưới
          ),
        );

        final topPx = img.decodeJpg(topRes.previewJpegFrames.first)!.getPixel(120, 120);
        final botPx = img.decodeJpg(botRes.previewJpegFrames.first)!.getPixel(120, 120);
        expect(topPx.r, greaterThan(180));
        expect(topPx.b, lessThan(70));
        expect(botPx.b, greaterThan(180));
        expect(botPx.r, lessThan(70));
      },
    );
  });
}
