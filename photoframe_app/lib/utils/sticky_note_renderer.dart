import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'image_processor.dart';

enum StickyNoteTheme { warmYellow, sakuraPink, skyBlue, midnightNeon }

class StickyNoteStyle {
  final Color bgTop;
  final Color bgBottom;
  final Color border;
  final Color tape;
  final Color text;
  final Color footerText;
  final bool dark;

  const StickyNoteStyle({
    required this.bgTop,
    required this.bgBottom,
    required this.border,
    required this.tape,
    required this.text,
    required this.footerText,
    this.dark = false,
  });
}

StickyNoteStyle stickyNoteStyleFor(StickyNoteTheme theme) {
  switch (theme) {
    case StickyNoteTheme.warmYellow:
      return const StickyNoteStyle(
        bgTop: Color(0xFFFFF8C5),
        bgBottom: Color(0xFFFFEE93),
        border: Color(0xFFE0C860),
        tape: Color(0xCCFF8A65),
        text: Color(0xFF1F2937),
        footerText: Color(0xFF6B7280),
      );
    case StickyNoteTheme.sakuraPink:
      return const StickyNoteStyle(
        bgTop: Color(0xFFFFEDF2),
        bgBottom: Color(0xFFFFD6E3),
        border: Color(0xFFF3A6BE),
        tape: Color(0xCCEC4899),
        text: Color(0xFF3F1D2B),
        footerText: Color(0xFF834860),
      );
    case StickyNoteTheme.skyBlue:
      return const StickyNoteStyle(
        bgTop: Color(0xFFEAF7FF),
        bgBottom: Color(0xFFCFEFFF),
        border: Color(0xFF7DD3FC),
        tape: Color(0xCC0284C7),
        text: Color(0xFF0F2942),
        footerText: Color(0xFF476985),
      );
    case StickyNoteTheme.midnightNeon:
      return const StickyNoteStyle(
        bgTop: Color(0xFF111827),
        bgBottom: Color(0xFF090D16),
        border: Color(0xFF00C2FF),
        tape: Color(0xCC00E5FF),
        text: Color(0xFFF8FAFC),
        footerText: Color(0xFF7CE7FF),
        dark: true,
      );
  }
}

class StickyNoteLayout {
  final TextPainter textPainter;
  final double fontSize;
  final double textX;
  final double textY;

  const StickyNoteLayout({
    required this.textPainter,
    required this.fontSize,
    required this.textX,
    required this.textY,
  });
}

StickyNoteLayout resolveStickyNoteLayout(String message, StickyNoteStyle st) {
  const double dSize = 240.0;
  final cleanMsg = message.trim();
  double fontSize;
  if (cleanMsg.length <= 24) {
    fontSize = 24;
  } else if (cleanMsg.length <= 55) {
    fontSize = 19;
  } else if (cleanMsg.length <= 95) {
    fontSize = 16;
  } else {
    fontSize = 14;
  }

  const maxTextW = 192.0;
  const maxTextH = 158.0;
  late TextPainter tp;
  while (fontSize >= 11.5) {
    tp = TextPainter(
      text: TextSpan(
        text: cleanMsg,
        style: TextStyle(
          color: st.text,
          fontSize: fontSize,
          fontWeight: FontWeight.w700,
          height: 1.28,
        ),
      ),
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
      maxLines: 8,
      ellipsis: '...',
    )..layout(maxWidth: maxTextW);
    if (tp.height <= maxTextH) break;
    fontSize -= 1.5;
  }

  return StickyNoteLayout(
    textPainter: tp,
    fontSize: fontSize,
    textX: (dSize - tp.width) / 2.0,
    textY: max(32.0, 26.0 + (maxTextH - tp.height) / 2.0),
  );
}

/// Kết xuất lời nhắn tiếng Việt có dấu + emoji thành ảnh thẻ 240×240 JPEG sắc nét
/// để gửi qua LAN hoặc Telegram mà không cần nạp thêm bộ font vào Flash ESP32.
Future<Uint8List> renderStickyNoteJpeg240({
  required String message,
  StickyNoteTheme theme = StickyNoteTheme.warmYellow,
  String footer = '',
}) async {
  const int size = 240;
  const double dSize = 240.0;
  final st = stickyNoteStyleFor(theme);

  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);

  // Nền ngoài nhẹ nếu muốn cảm giác giấy nổi
  canvas.drawRect(
    const Rect.fromLTWH(0, 0, dSize, dSize),
    Paint()..color = st.dark ? const Color(0xFF04060A) : const Color(0xFF141824),
  );

  final cardRect = RRect.fromRectAndRadius(
    const Rect.fromLTWH(10, 14, 220, 214),
    const Radius.circular(16),
  );
  canvas.drawRRect(
    cardRect,
    Paint()
      ..shader = ui.Gradient.linear(
        const Offset(0, 14),
        const Offset(0, 228),
        [st.bgTop, st.bgBottom],
      ),
  );
  canvas.drawRRect(
    cardRect,
    Paint()
      ..color = st.border
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0,
  );

  // Băng dính giấy trang trí ở cạnh trên thẻ
  final tapeRect = RRect.fromRectAndRadius(
    const Rect.fromLTWH(86, 6, 68, 16),
    const Radius.circular(4),
  );
  canvas.drawRRect(tapeRect, Paint()..color = st.tape);

  // Tự động co cỡ chữ hợp lý theo độ dài tin nhắn để tối đa hóa độ rõ trên 240×240
  final layout = resolveStickyNoteLayout(message, st);
  layout.textPainter.paint(canvas, Offset(layout.textX, layout.textY));

  if (footer.trim().isNotEmpty) {
    final ftp = TextPainter(
      text: TextSpan(
        text: footer.trim(),
        style: TextStyle(
          color: st.footerText,
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
        ),
      ),
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '...',
    )..layout(maxWidth: 192);
    ftp.paint(canvas, Offset((dSize - ftp.width) / 2.0, 200));
  }

  final pic = recorder.endRecording();
  final rendered = await pic.toImage(size, size);
  pic.dispose();
  final byteData = await rendered.toByteData(format: ui.ImageByteFormat.rawRgba);
  rendered.dispose();
  if (byteData == null) {
    throw Exception('Failed to rasterize sticky note');
  }

  return encodeRgbaForFrame(
    EncodeRgbaFrameRequest(
      photoRgba: byteData.buffer.asUint8List(),
      size: size,
      deepBlack: false,
      highQualityChroma: true,
      polaroid: false,
    ),
  );
}
