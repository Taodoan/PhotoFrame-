import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:photoframe_studio/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets(
    'PhotoFrameStudioApp supports separate Polaroid vs frameless notes, GIF Polaroid toggle rule, zero-slip handwriting pad, and narrow-phone layout',
    (WidgetTester tester) async {
      // Kiểm tra luôn trên kích thước màn hình điện thoại hẹp phổ biến (360×800) để bắt mọi lỗi tràn viền
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      SharedPreferences.setMockInitialValues({'pf_frame_host': '192.168.4.1'});

      await tester.pumpWidget(const PhotoFrameStudioApp());
      await tester.pumpAndSettle();

      // 1. Mặc định không bật Polaroid -> tab là "Chữ kỷ niệm", nhập chữ riêng cho ảnh không khung
      expect(find.text('🖼️ Viền Polaroid'), findsOneWidget);
      await tester.ensureVisible(find.text('Chữ kỷ niệm'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Chữ kỷ niệm'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byType(TextField).first);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextField).first,
        'Chữ ảnh không khung',
      );
      await tester.pumpAndSettle();

      // 2. Quay lại Cắt & Khung -> bật Viền Polaroid -> kiểm tra tách riêng trạng thái chữ Polaroid
      await tester.ensureVisible(find.text('Cắt & Khung'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cắt & Khung'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('🖼️ Viền Polaroid'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('🖼️ Viền Polaroid'));
      await tester.pumpAndSettle();

      expect(find.text('Chữ Polaroid'), findsOneWidget);
      expect(find.text('✍️ Ghi chữ Polaroid'), findsOneWidget);
      await tester.ensureVisible(find.text('✍️ Ghi chữ Polaroid'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('✍️ Ghi chữ Polaroid'));
      await tester.pumpAndSettle();

      // Ô chữ Polaroid phải trống hoàn toàn (tách biệt với chữ không khung!)
      await tester.ensureVisible(find.byType(TextField).first);
      await tester.pumpAndSettle();
      final polaroidField = tester.widget<TextField>(find.byType(TextField).first);
      expect(polaroidField.controller?.text, isEmpty);
      await tester.enterText(find.byType(TextField).first, 'Ký tên Polaroid');
      await tester.pumpAndSettle();

      // Tắt Polaroid -> chữ không khung cũ vẫn còn nguyên vẹn
      await tester.ensureVisible(find.text('Cắt & Khung'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cắt & Khung'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('🖼️ Viền Polaroid'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('🖼️ Viền Polaroid'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Chữ kỷ niệm'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Chữ kỷ niệm'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byType(TextField).first);
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byType(TextField).first).controller?.text,
        'Chữ ảnh không khung',
      );

      // Thử ô Viết tay: kéo dọc lên/xuống mạnh không làm ListView bị trượt trang và không mất nét
      await tester.ensureVisible(find.text('✍️ Viết tay'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('✍️ Viết tay'));
      await tester.pumpAndSettle();

      final hintFinder = find.text(
        'Dùng ngón tay viết chữ hoặc ký tên trực tiếp vào đây...',
      );
      await tester.ensureVisible(hintFinder);
      await tester.pumpAndSettle();
      expect(hintFinder, findsOneWidget);

      final scrollableState = tester.state<ScrollableState>(
        find.descendant(
          of: find.byType(ListView).first,
          matching: find.byType(Scrollable),
        ),
      );
      final scrollBefore = scrollableState.position.pixels;

      final padCenter = tester.getCenter(hintFinder);
      final gesture = await tester.startGesture(padCenter);
      await tester.pump();
      await gesture.moveBy(const Offset(0, -45)); // kéo dọc lên trên (thường dễ làm cuộn ListView nhất)
      await tester.pump();
      await gesture.moveBy(const Offset(18, 55)); // kéo dọc xuống dưới
      await tester.pump();
      await gesture.up();
      await tester.pumpAndSettle();

      // Khẳng định trang KHÔNG hề bị cuộn lệch đi dù chỉ 0.1px và nét bút đã được lưu!
      expect(scrollableState.position.pixels, equals(scrollBefore));
      expect(hintFinder, findsNothing);

      // 3. Chuyển sang chế độ Ảnh động (GIF):
      // Khi chưa bật Viền Polaroid -> ẩn hoàn toàn công cụ viết chữ
      await tester.ensureVisible(find.text('🎞️ Ảnh động (GIF)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('🎞️ Ảnh động (GIF)'));
      await tester.pumpAndSettle();
      expect(find.text('Chọn ảnh GIF / WebP'), findsOneWidget);
      expect(find.text('Căn khung & Zoom GIF'), findsOneWidget);
      expect(find.text('⬆️ Phần trên'), findsOneWidget);
      expect(find.text('✍️ Chữ & Ký tên trên khung Polaroid'), findsNothing);

      // Bật Viền Polaroid cho GIF -> hiện ngay bộ công cụ gõ chữ & viết tay riêng cho GIF Polaroid
      await tester.ensureVisible(find.text('🖼️ Viền Polaroid'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('🖼️ Viền Polaroid'));
      await tester.pumpAndSettle();
      expect(find.text('✍️ Chữ & Ký tên trên khung Polaroid'), findsOneWidget);

      // 4. Chuyển qua tab Thiết bị -> kiểm tra mục Gửi từ xa, Thiệp Sticky Note TV, Màn hình/Ngủ đêm & OTA
      await tester.tap(find.text('Thiết bị'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('🔍 Tự lấy Chat ID'));
      await tester.pumpAndSettle();
      expect(find.text('🔍 Tự lấy Chat ID'), findsOneWidget);
      expect(find.text('Đồng bộ lên Khung'), findsOneWidget);
      expect(find.text('Vàng ấm'), findsOneWidget);
      await tester.ensureVisible(find.text('Chọn file .bin & Nạp OTA'));
      await tester.pumpAndSettle();
      expect(find.text('90°'), findsOneWidget);
      expect(find.text('Chọn file .bin & Nạp OTA'), findsOneWidget);
    },
  );
}
