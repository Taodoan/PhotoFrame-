import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:photoframe_studio/l10n/app_strings.dart';
import 'package:photoframe_studio/main.dart';
import 'package:photoframe_studio/services/frame_api.dart';
import 'package:photoframe_studio/utils/sticky_note_renderer.dart';
import 'package:photoframe_studio/widgets/albums_section.dart';
import 'package:photoframe_studio/widgets/sticky_note_preview.dart';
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

      // 4. Chuyển qua tab Thiết bị -> kiểm tra mục Gửi từ xa, Thiệp Sticky Note TV (live preview), Màn hình/Ngủ đêm (xoay trực quan), QR Wi-Fi & OTA
      await tester.tap(find.text('Thiết bị'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('🔍 Tự lấy Chat ID'));
      await tester.pumpAndSettle();
      expect(find.text('🔍 Tự lấy Chat ID'), findsOneWidget);
      expect(find.text('Đồng bộ lên Khung'), findsOneWidget);
      expect(find.text('Vàng ấm'), findsOneWidget);
      expect(find.byKey(const ValueKey('sticky_note_live_preview')), findsOneWidget);

      // Nhập lời nhắn -> kiểm tra live preview cập nhật tức thì
      final noteField = find.widgetWithText(
        TextField,
        'Gửi nhanh lời nhắn chữ lên màn hình khung...',
      );
      await tester.ensureVisible(noteField);
      await tester.pumpAndSettle();
      await tester.enterText(noteField, 'Chúc ngủ ngon!');
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('sticky_note_live_preview')),
          matching: find.text('Chúc ngủ ngon!'),
        ),
        findsOneWidget,
      );

      // Kiểm tra 4 thẻ xoay trực quan & nút Hiện QR Wi-Fi
      await tester.ensureVisible(find.byKey(const ValueKey('rot_90')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('rot_0')), findsOneWidget);
      expect(find.byKey(const ValueKey('rot_90')), findsOneWidget);
      expect(find.byKey(const ValueKey('rot_180')), findsOneWidget);
      expect(find.byKey(const ValueKey('rot_270')), findsOneWidget);
      expect(find.text('90°'), findsOneWidget);

      await tester.ensureVisible(find.text('Chọn file .bin & Nạp OTA'));
      await tester.pumpAndSettle();
      expect(find.text('Chọn file .bin & Nạp OTA'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('show_wifi_qr_btn')),
        250,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.pumpAndSettle();
      expect(find.text('Hiện QR Wi-Fi'), findsOneWidget);

      // Kiểm tra nhãn bộ lọc màu mới ("Rực rỡ" / "Vivid")
      expect(AppStrings.vi.filterVivid, 'Rực rỡ');
      expect(AppStrings.en.filterVivid, 'Vivid');
    },
  );

  testWidgets('StickyNotePreview updates text, footer and theme immediately', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: StickyNotePreview(
            message: 'Yêu thương ❤️',
            theme: StickyNoteTheme.sakuraPink,
            footer: '💌 21:45',
          ),
        ),
      ),
    );
    expect(find.text('Yêu thương ❤️'), findsOneWidget);
    expect(find.text('💌 21:45'), findsOneWidget);
  });

  testWidgets('AlbumsSection accepts dragged photo reference and triggers play callback', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final api = FrameApiService(
      client: MockClient((_) async => http.Response('Not found', 404)),
    );
    addTearDown(api.dispose);

    AlbumsState state = const AlbumsState(
      activeAlbumId: '',
      albums: [
        FrameAlbum(
          id: 'alb_1',
          name: 'Kỷ niệm',
          photos: ['/photo_001.jpg'],
          slideSec: 10,
          random: true,
        ),
      ],
    );
    String? playedAlbumId;
    bool? playedState;

    final photos = [
      PhotoItem(name: '/photo_001.jpg', size: 1000, active: true),
      PhotoItem(name: '/photo_002.jpg', size: 1200, active: false),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (ctx, setState) => Column(
              children: [
                AlbumsSection(
                  s: AppStrings.vi,
                  api: api,
                  albumsState: state,
                  availablePhotos: photos,
                  slideshowActive: false,
                  frameActiveAlbumId: '',
                  ready: true,
                  busy: false,
                  onAlbumsChanged: (next) => setState(() => state = next),
                  onTogglePlayAlbum: (alb, play) async {
                    playedAlbumId = alb.id;
                    playedState = play;
                  },
                  onPlayAllPhotos: () async {},
                  onToast: (msg, {error = false}) {},
                ),
                const SizedBox(height: 16),
                Draggable<String>(
                  data: '/photo_002.jpg',
                  feedback: const SizedBox(width: 40, height: 40),
                  child: const SizedBox(
                    key: ValueKey('drag_src'),
                    width: 60,
                    height: 60,
                    child: ColoredBox(color: Colors.blue),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    expect(find.text('Kho ảnh chung • 0 KB nhân bản'), findsOneWidget);
    expect(find.text('1 ảnh'), findsOneWidget);

    // Drag /photo_002.jpg onto album card -> adds reference without duplication
    final start = tester.getCenter(find.byKey(const ValueKey('drag_src')));
    final end = tester.getCenter(find.byKey(const ValueKey('album_card_alb_1')));
    final gesture = await tester.startGesture(start);
    await tester.pump();
    await gesture.moveTo(end);
    await tester.pump();
    expect(find.text('Thả để thêm'), findsOneWidget);
    await gesture.up();
    await tester.pumpAndSettle();

    expect(state.albums.single.photos, ['/photo_001.jpg', '/photo_002.jpg']);
    expect(find.text('2 ảnh'), findsOneWidget);

    // Tap Play button on album card
    await tester.tap(find.byKey(const ValueKey('album_play_alb_1')));
    await tester.pumpAndSettle();
    expect(playedAlbumId, 'alb_1');
    expect(playedState, isTrue);
  });
}
