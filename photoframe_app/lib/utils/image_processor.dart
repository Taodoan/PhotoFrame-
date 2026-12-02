import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

enum ColorPreset { none, vivid, warm, vintage, bw }

/// Ma trận màu 4×5 dùng chung cho cả GPU Canvas Preview 60fps và lúc xuất ảnh 240×240
List<double>? colorMatrixForPreset(ColorPreset preset) {
  switch (preset) {
    case ColorPreset.none:
      return null;
    case ColorPreset.vivid:
      return const <double>[
        1.26, -0.18, -0.04, 0, -5,
        -0.09, 1.21, -0.04, 0, -5,
        -0.09, -0.18, 1.35, 0, -5,
        0, 0, 0, 1, 0,
      ];
    case ColorPreset.warm:
      return const <double>[
        1.10, 0.02, -0.02, 0, 6,
        0.01, 1.03, -0.01, 0, 2,
        -0.03, -0.04, 0.90, 0, -6,
        0, 0, 0, 1, 0,
      ];
    case ColorPreset.vintage:
      return const <double>[
        0.78, 0.24, 0.06, 0, 12,
        0.12, 0.78, 0.08, 0, 10,
        0.08, 0.16, 0.62, 0, 4,
        0, 0, 0, 1, 0,
      ];
    case ColorPreset.bw:
      return const <double>[
        0.34, 0.66, 0.13, 0, -14,
        0.34, 0.66, 0.13, 0, -14,
        0.34, 0.66, 0.13, 0, -14,
        0, 0, 0, 1, 0,
      ];
  }
}

/// Tách hoàn toàn ảnh khỏi bảng màu indexed (palette 8-bit của GIF/PNG8) và trộn kênh Alpha
/// sang không gian RGB 24-bit độc lập trước khi áp bộ lọc màu hoặc Deep Black.
/// Đây là bước then chốt khắc phục lỗi vỡ hạt nhiễu khi áp bộ lọc lên file GIF!
img.Image _ensureTrueRgb(img.Image src, {int bgR = 255, int bgG = 255, int bgB = 255}) {
  if (!src.hasPalette && src.numChannels == 3 && src.format == img.Format.uint8) {
    return src;
  }
  final out = img.Image(width: src.width, height: src.height, numChannels: 3);
  for (int y = 0; y < src.height; y++) {
    for (int x = 0; x < src.width; x++) {
      final px = src.getPixel(x, y);
      final r = px.r.toInt().clamp(0, 255);
      final g = px.g.toInt().clamp(0, 255);
      final b = px.b.toInt().clamp(0, 255);
      if (src.numChannels >= 4 || src.hasPalette) {
        final a = px.a.toInt().clamp(0, 255);
        if (a == 255) {
          out.setPixelRgb(x, y, r, g, b);
        } else if (a == 0) {
          out.setPixelRgb(x, y, bgR, bgG, bgB);
        } else {
          final alpha = a / 255.0;
          final inv = 1.0 - alpha;
          out.setPixelRgb(
            x,
            y,
            (r * alpha + bgR * inv).round().clamp(0, 255),
            (g * alpha + bgG * inv).round().clamp(0, 255),
            (b * alpha + bgB * inv).round().clamp(0, 255),
          );
        }
      } else {
        out.setPixelRgb(x, y, r, g, b);
      }
    }
  }
  return out;
}

void applyColorPresetInPlace(img.Image work, ColorPreset preset) {
  final m = colorMatrixForPreset(preset);
  if (m == null) return;
  for (int y = 0; y < work.height; y++) {
    for (int x = 0; x < work.width; x++) {
      final p = work.getPixel(x, y);
      final r = p.r.toDouble();
      final g = p.g.toDouble();
      final b = p.b.toDouble();
      work.setPixelRgb(
        x,
        y,
        (m[0] * r + m[1] * g + m[2] * b + m[4]).round().clamp(0, 255),
        (m[5] * r + m[6] * g + m[7] * b + m[9]).round().clamp(0, 255),
        (m[10] * r + m[11] * g + m[12] * b + m[14]).round().clamp(0, 255),
      );
    }
  }
}

class CropTransform {
  final double selX;
  final double selY;
  final double selW;
  final double selH;
  final double viewScale;
  final double viewTx;
  final double viewTy;
  final double canvasSize;

  const CropTransform({
    required this.selX,
    required this.selY,
    required this.selW,
    required this.selH,
    this.viewScale = 1.0,
    this.viewTx = 0.0,
    this.viewTy = 0.0,
    this.canvasSize = 480.0,
  });
}

class ImageProcessRequest {
  final Uint8List rawBytes;
  final int rotateTurns;
  final bool deepBlack;
  final bool highQualityChroma;
  final ColorPreset preset;
  final bool polaroid;
  final CropTransform? crop;

  const ImageProcessRequest({
    required this.rawBytes,
    required this.rotateTurns,
    required this.deepBlack,
    this.highQualityChroma = true,
    this.preset = ColorPreset.none,
    this.polaroid = false,
    this.crop,
  });
}

class PreparedEditorSource {
  final Uint8List normalizedPngBytes;
  final int width;
  final int height;

  const PreparedEditorSource({
    required this.normalizedPngBytes,
    required this.width,
    required this.height,
  });
}

class EncodeRgbaFrameRequest {
  final Uint8List photoRgba;
  final Uint8List? textRgba;
  final int size;
  final bool deepBlack;
  final bool highQualityChroma;
  final bool polaroid;

  const EncodeRgbaFrameRequest({
    required this.photoRgba,
    this.textRgba,
    this.size = 240,
    required this.deepBlack,
    this.highQualityChroma = true,
    this.polaroid = false,
  });
}

class MiniAnimationBuildRequest {
  final Uint8List? animatedFileBytes;
  final List<Uint8List>? multiPhotoBytes;
  final Uint8List? overlayRgba240; // Lớp chữ / chữ ký viết tay trên khung Polaroid GIF
  final int maxFrames;
  final int frameDelayMs;
  final ColorPreset preset;
  final bool deepBlack;
  final bool polaroid;
  final double zoom; // 1.0 .. 3.0
  final double panX; // -1.0 (trái) .. 1.0 (phải)
  final double panY; // -1.0 (trên) .. 1.0 (dưới)

  const MiniAnimationBuildRequest({
    this.animatedFileBytes,
    this.multiPhotoBytes,
    this.overlayRgba240,
    this.maxFrames = 10,
    this.frameDelayMs = 110,
    this.preset = ColorPreset.none,
    this.deepBlack = true,
    this.polaroid = false,
    this.zoom = 1.0,
    this.panX = 0.0,
    this.panY = 0.0,
  });
}

class MiniAnimationResult {
  final Uint8List pfaBytes;
  final List<Uint8List> previewJpegFrames;
  final int frameDelayMs;

  const MiniAnimationResult({
    required this.pfaBytes,
    required this.previewJpegFrames,
    required this.frameDelayMs,
  });
}

class PolaroidMetrics {
  static const int padSide = 13;
  static const int padTop = 13;
  static const int padBottom = 47;

  static int innerLeft(int s) => (s * padSide / 240).round();
  static int innerTop(int s) => (s * padTop / 240).round();
  static int innerRight(int s) => s - innerLeft(s);
  static int innerBottom(int s) => s - (s * padBottom / 240).round();
}

final List<int> _deepBlackLut = _buildDeepBlackLut();

List<int> _buildDeepBlackLut() {
  const blackFloor = 16;
  const gamma = 1.18;
  return List<int>.generate(256, (i) {
    if (i <= blackFloor) return 0;
    double norm = (i - blackFloor) / (255 - blackFloor);
    norm = pow(norm, gamma).toDouble();
    norm = norm < 0.5
        ? 0.5 * pow(2 * norm, 1.08)
        : 1 - 0.5 * pow(2 * (1 - norm), 1.08);
    return (norm * 255).round().clamp(0, 255);
  });
}

img.Image _progressiveResize(img.Image src, int targetW, int targetH) {
  var cur = _ensureTrueRgb(src);
  while (cur.width > targetW * 2 && cur.height > targetH * 2) {
    cur = img.copyResize(
      cur,
      width: max(targetW, cur.width ~/ 2),
      height: max(targetH, cur.height ~/ 2),
      interpolation: img.Interpolation.average,
    );
  }
  if (cur.width != targetW || cur.height != targetH) {
    cur = img.copyResize(
      cur,
      width: targetW,
      height: targetH,
      interpolation: img.Interpolation.cubic,
    );
  }
  return _ensureTrueRgb(cur);
}

void applyDeepBlackInRegion(
  img.Image work, {
  int left = 0,
  int top = 0,
  int? right,
  int? bottom,
}) {
  final rx = (right ?? work.width).clamp(0, work.width);
  final by = (bottom ?? work.height).clamp(0, work.height);
  const satBoost = 1.08;

  for (int y = top.clamp(0, work.height); y < by; y++) {
    for (int x = left.clamp(0, work.width); x < rx; x++) {
      final pixel = work.getPixel(x, y);
      final r = _deepBlackLut[pixel.r.toInt().clamp(0, 255)];
      final g = _deepBlackLut[pixel.g.toInt().clamp(0, 255)];
      final b = _deepBlackLut[pixel.b.toInt().clamp(0, 255)];
      final luma = 0.299 * r + 0.587 * g + 0.114 * b;
      work.setPixelRgb(
        x,
        y,
        (luma + (r - luma) * satBoost).round().clamp(0, 255),
        (luma + (g - luma) * satBoost).round().clamp(0, 255),
        (luma + (b - luma) * satBoost).round().clamp(0, 255),
      );
    }
  }
}

void applyPolaroidBorderInPlace(img.Image canvas) {
  final s = canvas.width;
  final il = PolaroidMetrics.innerLeft(s);
  final it = PolaroidMetrics.innerTop(s);
  final ir = PolaroidMetrics.innerRight(s);
  final ib = PolaroidMetrics.innerBottom(s);

  for (int y = 0; y < s; y++) {
    for (int x = 0; x < s; x++) {
      final inside = x >= il && x < ir && y >= it && y < ib;
      if (!inside) {
        final onInnerRim =
            (x >= il - 1 && x <= ir && y >= it - 1 && y <= ib) && !inside;
        if (onInnerRim) {
          canvas.setPixelRgb(x, y, 216, 211, 200);
        } else {
          canvas.setPixelRgb(x, y, 250, 247, 240);
        }
      }
    }
  }
}

void _compositeRgbaOverlay(img.Image dst, Uint8List overlayRgba) {
  final s = dst.width;
  if (overlayRgba.length < s * s * 4) return;
  for (int y = 0; y < s; y++) {
    for (int x = 0; x < s; x++) {
      final idx = (y * s + x) * 4;
      final ta = overlayRgba[idx + 3];
      if (ta == 0) continue;
      final tr = overlayRgba[idx];
      final tg = overlayRgba[idx + 1];
      final tb = overlayRgba[idx + 2];
      if (ta == 255) {
        dst.setPixelRgb(x, y, tr, tg, tb);
      } else {
        final p = dst.getPixel(x, y);
        final a = ta / 255.0;
        final inv = 1.0 - a;
        dst.setPixelRgb(
          x,
          y,
          (tr * a + p.r * inv).round().clamp(0, 255),
          (tg * a + p.g * inv).round().clamp(0, 255),
          (tb * a + p.b * inv).round().clamp(0, 255),
        );
      }
    }
  }
}

Uint8List _encodeFrameJpg(img.Image image, {required bool highQualityChroma}) {
  final chroma =
      highQualityChroma ? img.JpegChroma.yuv444 : img.JpegChroma.yuv420;
  var encoded = img.encodeJpg(
    image,
    quality: highQualityChroma ? 94 : 88,
    chroma: chroma,
  );
  if (encoded.length > 280 * 1024) {
    encoded = img.encodeJpg(image, quality: 85, chroma: img.JpegChroma.yuv420);
  }
  return Uint8List.fromList(encoded);
}

PreparedEditorSource _prepareEditorSourceIsolate(Uint8List rawBytes) {
  final decoded = img.decodeImage(rawBytes);
  if (decoded == null) {
    throw Exception('Không thể giải mã định dạng ảnh này');
  }
  var work = _ensureTrueRgb(img.bakeOrientation(decoded));
  const maxDim = 1440;
  if (work.width > maxDim || work.height > maxDim) {
    final scale = maxDim / max(work.width, work.height);
    final nw = max(1, (work.width * scale).round());
    final nh = max(1, (work.height * scale).round());
    work = _progressiveResize(work, nw, nh);
  }
  return PreparedEditorSource(
    normalizedPngBytes: Uint8List.fromList(img.encodePng(work, level: 1)),
    width: work.width,
    height: work.height,
  );
}

Future<PreparedEditorSource> prepareEditorSource(Uint8List rawBytes) {
  return compute(_prepareEditorSourceIsolate, rawBytes);
}

Uint8List _encodeRgbaFrameIsolate(EncodeRgbaFrameRequest req) {
  final s = req.size;
  final rawImg = img.Image.fromBytes(
    width: s,
    height: s,
    bytes: req.photoRgba.buffer,
    bytesOffset: req.photoRgba.offsetInBytes,
    numChannels: 4,
    order: img.ChannelOrder.rgba,
  );
  final out = _ensureTrueRgb(rawImg, bgR: 0, bgG: 0, bgB: 0);

  if (req.deepBlack) {
    if (req.polaroid) {
      applyDeepBlackInRegion(
        out,
        left: PolaroidMetrics.innerLeft(s),
        top: PolaroidMetrics.innerTop(s),
        right: PolaroidMetrics.innerRight(s),
        bottom: PolaroidMetrics.innerBottom(s),
      );
    } else {
      applyDeepBlackInRegion(out);
    }
  }

  if (req.textRgba != null) {
    _compositeRgbaOverlay(out, req.textRgba!);
  }

  return _encodeFrameJpg(out, highQualityChroma: req.highQualityChroma);
}

Future<Uint8List> encodeRgbaForFrame(EncodeRgbaFrameRequest req) {
  return compute(_encodeRgbaFrameIsolate, req);
}

Uint8List packPfaBinary(List<Uint8List> jpegFrames, {required int delayMs}) {
  if (jpegFrames.isEmpty || jpegFrames.length > 24) {
    throw ArgumentError('Số frame PFA phải từ 1 đến 24');
  }
  final clampedDelay = delayMs.clamp(50, 3000);
  int totalBytes = 8;
  for (final f in jpegFrames) {
    totalBytes += 6 + f.length;
  }

  final out = Uint8List(totalBytes);
  final bd = ByteData.sublistView(out);
  out[0] = 0x50; // 'P'
  out[1] = 0x46; // 'F'
  out[2] = 0x41; // 'A'
  out[3] = 0x31; // '1'
  out[4] = jpegFrames.length;
  bd.setUint16(5, clampedDelay, Endian.little);
  out[7] = 0;

  int offset = 8;
  for (final f in jpegFrames) {
    bd.setUint16(offset, clampedDelay, Endian.little);
    bd.setUint32(offset + 2, f.length, Endian.little);
    out.setRange(offset + 6, offset + 6 + f.length, f);
    offset += 6 + f.length;
  }
  return out;
}

img.Image _prepareSingle240Frame(
  img.Image rawFrame, {
  required ColorPreset preset,
  required bool deepBlack,
  required bool polaroid,
  Uint8List? overlayRgba240,
  double zoom = 1.0,
  double panX = 0.0,
  double panY = 0.0,
}) {
  const s = 240;
  final rgbSrc = _ensureTrueRgb(rawFrame);
  final z = zoom.clamp(1.0, 3.0);
  final pxNorm = panX.clamp(-1.0, 1.0);
  final pyNorm = panY.clamp(-1.0, 1.0);

  ({int x, int y, int w, int h}) computeCropRect(double targetAr) {
    final srcAr = rgbSrc.width / rgbSrc.height;
    int baseCw, baseCh;
    if (srcAr > targetAr) {
      baseCh = rgbSrc.height;
      baseCw = (baseCh * targetAr).round().clamp(1, rgbSrc.width);
    } else {
      baseCw = rgbSrc.width;
      baseCh = (baseCw / targetAr).round().clamp(1, rgbSrc.height);
    }
    final cw = (baseCw / z).round().clamp(1, rgbSrc.width);
    final ch = (baseCh / z).round().clamp(1, rgbSrc.height);
    final slackX = max(0, rgbSrc.width - cw);
    final slackY = max(0, rgbSrc.height - ch);
    final cx = ((slackX / 2.0) * (1.0 + pxNorm)).round().clamp(0, slackX);
    final cy = ((slackY / 2.0) * (1.0 + pyNorm)).round().clamp(0, slackY);
    return (x: cx, y: cy, w: cw, h: ch);
  }

  img.Image out;
  if (polaroid) {
    final il = PolaroidMetrics.innerLeft(s);
    final it = PolaroidMetrics.innerTop(s);
    final iw = PolaroidMetrics.innerRight(s) - il;
    final ih = PolaroidMetrics.innerBottom(s) - it;
    final cr = computeCropRect(iw / ih);
    final cropped = img.copyCrop(
      rgbSrc,
      x: cr.x,
      y: cr.y,
      width: cr.w,
      height: cr.h,
    );
    final inner = _progressiveResize(cropped, iw, ih);
    applyColorPresetInPlace(inner, preset);
    if (deepBlack) applyDeepBlackInRegion(inner);

    out = img.Image(width: s, height: s, numChannels: 3);
    applyPolaroidBorderInPlace(out);
    for (int y = 0; y < ih; y++) {
      for (int x = 0; x < iw; x++) {
        final px = inner.getPixel(x, y);
        out.setPixelRgb(il + x, it + y, px.r.toInt(), px.g.toInt(), px.b.toInt());
      }
    }
  } else {
    final cr = computeCropRect(1.0);
    final cropped = img.copyCrop(
      rgbSrc,
      x: cr.x,
      y: cr.y,
      width: cr.w,
      height: cr.h,
    );
    out = _progressiveResize(cropped, s, s);
    applyColorPresetInPlace(out, preset);
    if (deepBlack) applyDeepBlackInRegion(out);
  }

  if (polaroid && overlayRgba240 != null) {
    _compositeRgbaOverlay(out, overlayRgba240);
  }
  return out;
}

/// Giải mã chuẩn xác các frame động GIF/WebP sang không gian RGB 24-bit độc lập
/// (GifDecoder của package:image đã xử lý sẵn disposal/delta từng frame nhưng xuất ra
/// ảnh 1 kênh gắn palette 8-bit; ta lấy mẫu các frame cần dùng rồi tách hẳn khỏi palette
/// bằng _ensureTrueRgb để bộ lọc màu & Deep Black không làm vỡ hạt nhiễu).
List<img.Image> _extractFullRgbAnimationFrames(
  img.Image decoded,
  int maxFrames,
) {
  final srcFrames = decoded.frames;
  final count = min(maxFrames.clamp(2, 20), srcFrames.length);
  final sampled = <img.Image>[];
  for (int i = 0; i < count; i++) {
    final idx = ((i * srcFrames.length) / count).floor().clamp(
      0,
      srcFrames.length - 1,
    );
    sampled.add(_ensureTrueRgb(srcFrames[idx], bgR: 255, bgG: 255, bgB: 255));
  }
  return sampled;
}

MiniAnimationResult _buildMiniAnimationIsolate(MiniAnimationBuildRequest req) {
  final List<img.Image> rawImages;

  if (req.animatedFileBytes != null) {
    final decoded = img.decodeImage(req.animatedFileBytes!);
    if (decoded == null) {
      throw Exception('Không thể giải mã file ảnh động này');
    }
    if (decoded.frames.length <= 1) {
      throw Exception(
        'File này chỉ có 1 khung hình tĩnh! Hãy chọn file GIF/WebP động hoặc chọn nhiều ảnh.',
      );
    }
    rawImages = _extractFullRgbAnimationFrames(decoded, req.maxFrames);
  } else if (req.multiPhotoBytes != null && req.multiPhotoBytes!.length >= 2) {
    final list = req.multiPhotoBytes!;
    final count = min(req.maxFrames.clamp(2, 20), list.length);
    final loaded = <img.Image>[];
    for (int i = 0; i < count; i++) {
      final d = img.decodeImage(list[i]);
      if (d != null) {
        loaded.add(_ensureTrueRgb(img.bakeOrientation(d)));
      }
    }
    if (loaded.length < 2) {
      throw Exception('Cần ít nhất 2 ảnh hợp lệ để tạo ảnh động');
    }
    rawImages = loaded;
  } else {
    throw Exception('Cần chọn file GIF động hoặc ít nhất 2 ảnh');
  }

  final processedFrames = rawImages
      .map(
        (f) => _prepareSingle240Frame(
          f,
          preset: req.preset,
          deepBlack: req.deepBlack,
          polaroid: req.polaroid,
          overlayRgba240: req.polaroid ? req.overlayRgba240 : null,
          zoom: req.zoom,
          panX: req.panX,
          panY: req.panY,
        ),
      )
      .toList();

  List<Uint8List> encodeAllAtQuality(int q) {
    return processedFrames
        .map(
          (im) => Uint8List.fromList(
            img.encodeJpg(im, quality: q, chroma: img.JpegChroma.yuv420),
          ),
        )
        .toList();
  }

  const qualities = [82, 74, 65, 55, 45];
  List<Uint8List> encodedFrames = encodeAllAtQuality(qualities.first);
  for (int i = 1; i < qualities.length; i++) {
    final total = encodedFrames.fold<int>(8, (s, b) => s + 6 + b.length);
    if (total <= 265 * 1024) break;
    encodedFrames = encodeAllAtQuality(qualities[i]);
  }

  final pfa = packPfaBinary(encodedFrames, delayMs: req.frameDelayMs);
  if (pfa.length > 295 * 1024) {
    throw Exception(
      'Ảnh động quá chi tiết vượt giới hạn 300 KB! Hãy giảm số lượng frame xuống 6–8 frame.',
    );
  }

  return MiniAnimationResult(
    pfaBytes: pfa,
    previewJpegFrames: encodedFrames,
    frameDelayMs: req.frameDelayMs,
  );
}

Future<MiniAnimationResult> buildMiniAnimationPfa(
  MiniAnimationBuildRequest req,
) {
  return compute(_buildMiniAnimationIsolate, req);
}

Uint8List _processImageIsolate(ImageProcessRequest req) {
  final decoded = img.decodeImage(req.rawBytes);
  if (decoded == null) {
    throw Exception('Không thể giải mã định dạng ảnh này');
  }

  var work = _ensureTrueRgb(img.bakeOrientation(decoded));

  if (req.rotateTurns % 4 != 0) {
    work = img.copyRotate(work, angle: (req.rotateTurns % 4) * 90);
  }

  const targetSize = 240;
  img.Image finalCanvas;

  final crop = req.crop;
  if (crop == null) {
    finalCanvas = _prepareSingle240Frame(
      work,
      preset: req.preset,
      deepBlack: req.deepBlack,
      polaroid: req.polaroid,
    );
    return _encodeFrameJpg(finalCanvas, highQualityChroma: req.highQualityChroma);
  } else {
    final cw = crop.canvasSize;
    final ch = crop.canvasSize;
    final iw = work.width.toDouble();
    final ih = work.height.toDouble();
    final ar = iw / ih;
    double dw, dh;
    if (ar > cw / ch) {
      dh = ch;
      dw = dh * ar;
    } else {
      dw = cw;
      dh = dw / ar;
    }
    final dx = (cw - dw) / 2.0;
    final dy = (ch - dh) / 2.0;

    final imgX = crop.viewTx + crop.viewScale * dx;
    final imgY = crop.viewTy + crop.viewScale * dy;
    final imgW = crop.viewScale * dw;
    final imgH = crop.viewScale * dh;

    final fit = min(targetSize / crop.selW, targetSize / crop.selH);
    final ow = (crop.selW * fit).round().clamp(1, targetSize);
    final oh = (crop.selH * fit).round().clamp(1, targetSize);
    final ox = (targetSize - ow) ~/ 2;
    final oy = (targetSize - oh) ~/ 2;

    final scaledW = max(1, (imgW * fit).round());
    final scaledH = max(1, (imgH * fit).round());
    final scaledImg = _progressiveResize(work, scaledW, scaledH);
    applyColorPresetInPlace(scaledImg, req.preset);

    finalCanvas = img.Image(width: targetSize, height: targetSize, numChannels: 3);
    for (int y = 0; y < targetSize; y++) {
      for (int x = 0; x < targetSize; x++) {
        finalCanvas.setPixelRgb(x, y, 0, 0, 0);
      }
    }

    final destDrawX = (ox + (imgX - crop.selX) * fit).round();
    final destDrawY = (oy + (imgY - crop.selY) * fit).round();

    for (int y = oy; y < oy + oh; y++) {
      final sy = y - destDrawY;
      if (sy < 0 || sy >= scaledImg.height) continue;
      for (int x = ox; x < ox + ow; x++) {
        final sx = x - destDrawX;
        if (sx < 0 || sx >= scaledImg.width) continue;
        final srcPx = scaledImg.getPixel(sx, sy);
        finalCanvas.setPixelRgb(
          x,
          y,
          srcPx.r.toInt(),
          srcPx.g.toInt(),
          srcPx.b.toInt(),
        );
      }
    }

    if (req.polaroid) {
      applyPolaroidBorderInPlace(finalCanvas);
    }

    if (req.deepBlack) {
      if (req.polaroid) {
        applyDeepBlackInRegion(
          finalCanvas,
          left: PolaroidMetrics.innerLeft(targetSize),
          top: PolaroidMetrics.innerTop(targetSize),
          right: PolaroidMetrics.innerRight(targetSize),
          bottom: PolaroidMetrics.innerBottom(targetSize),
        );
      } else {
        applyDeepBlackInRegion(finalCanvas);
      }
    }

    return _encodeFrameJpg(finalCanvas, highQualityChroma: req.highQualityChroma);
  }
}

Future<Uint8List> processPhotoForFrame(
  Uint8List rawBytes, {
  int rotateTurns = 0,
  bool deepBlack = true,
  bool highQualityChroma = true,
  ColorPreset preset = ColorPreset.none,
  bool polaroid = false,
  CropTransform? crop,
}) {
  return compute(
    _processImageIsolate,
    ImageProcessRequest(
      rawBytes: rawBytes,
      rotateTurns: rotateTurns,
      deepBlack: deepBlack,
      highQualityChroma: highQualityChroma,
      preset: preset,
      polaroid: polaroid,
      crop: crop,
    ),
  );
}
