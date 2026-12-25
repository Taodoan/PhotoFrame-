# PhotoFrame Studio — Móc Khóa Ảnh Số ESP32-S2 (`v2.5.1`)

Khung ảnh số mini bỏ túi / móc khóa chạy pin sử dụng **Wemos D1 Mini ESP32-S2** (320 KB SRAM, 4 MB Flash) và màn hình IPS **ST7789 1.54" 240×240**, đi kèm **Ứng dụng Android (Flutter)** và **Web Studio nén Gzip** tích hợp ngay trên mạch.

---

## Tính năng chính

### Firmware ESP32-S2 (`ESP32S2_PhotoFrame_Modular`)
- **Hiển thị & Ảnh động (`.pfa`)**: Giải mã JPEG, BMP và chuỗi ảnh động **PFA1** (tới 24 frame), giữ mở handle `LittleFS` liên tục giúp lật frame mượt và không giật lag.
- **Tối ưu tấm nền IPS & Sửa lỗi xoay 180°**: Tinh chỉnh `GAMSET` + `VCOMS` (*IPS Deep Black*), điều chỉnh độ sáng PWM theo đường cong gamma, sửa cấu hình `ST7789` (`memory_height = 320` khớp phần cứng panel 240×240) giúp xoay `0° / 90° / 180° / 270°` căn chuẩn không bị xếp hình.
- **Giao diện, Ngôn ngữ & Hoạt ảnh mượt (`display_mgr`, `wifi_mgr`)**:
  - **Đồng bộ ngôn ngữ khung ảnh (`VI / EN`)**: Lưu qua NVS (`lang`), tự động đồng bộ từ App/Web (`vi` không dấu cho Font2 / `en`) trên toàn bộ thông báo, menu, QR, pin và OTA.
  - **Bảo mật màn hình khởi động**: Ẩn hoàn toàn tên Wi-Fi (`staSsid`) và **mọi địa chỉ IP** (cả STA lẫn AP) khi khởi động/kết nối; giữ hiển thị tên `apSsid` khi chạy chế độ AP (không kèm IP).
  - **Popup pin trượt mượt không nháy (`v2.5.1`)**: Trượt xuống từ cạnh trên màn hình khi bấm `BOOT`, giữ ổn định ~5s (không chớp nháy lại) rồi trượt lên gọn gàng mà không cấp phát framebuffer lớn trên SRAM.
  - **Khóa nhấn đơn `BOOT` trong 5s hiển thị pin (`v2.5.1`)**: Khi popup pin đang hiện/trượt, nhấn đơn `BOOT` bị bỏ qua (không reset/nháy popup); nhấn đúp vẫn mở Menu ngay và nhấn giữ hoạt động bình thường.
  - **Chuyển cảnh mượt toàn màn hình (`v2.5.1`)**: Làm dịu hiệu ứng fade-out/fade-in đèn nền và thanh tiến trình cục bộ trên màn khởi động, Wi-Fi, nguồn, menu, QR, đổi ảnh, xoay màn, ngủ đêm và OTA.
  - **Menu `BOOT` 4 mục nhỏ gọn + thanh thông tin Wi-Fi**: Gồm `1. QR App`, `2. QR Wi-Fi` (mặc định mở **Trang 1: QR Wi-Fi AP**, bấm đơn `BOOT` trượt ngang mượt sang **Trang 2: QR Wi-Fi đã lưu** nếu có), `3. Xoa Key`, `4. Reset cai dat` (giữ nguyên ảnh).
  - **Xác minh nhấn giữ `400 ms`**: Nhấn `< 400 ms` là chuyển mục menu; nhấn `>= 400 ms` mới tính giữ và bắt đầu chạy thanh tiến trình từ `0%` tới `100%` (trừ sẵn `400 ms` đầu).
- **Quản lý nguồn Móc khóa chạy Pin (`power_mgr`)**:
  - Cấp nguồn `VCC` màn hình qua cặp **GPIO 4 + GPIO 5** đấu song song dòng cao (`GPIO_DRIVE_CAP_3`) để ngắt hoàn toàn màn hình khi ngủ.
  - Đọc điện áp & `% pin` LiPo qua cầu phân áp trên **GPIO 1**, tự phát hiện khi chưa gắn trở phân áp và cho phép **hiệu chuẩn (`Calib`) điện áp thực tế** trực tiếp từ App/Web (lưu NVS).
  - **Eco Mode Wi-Fi**: Tự động tắt radio Wi-Fi & hạ xung CPU xuống **80 MHz** sau 3–15 phút rảnh (khi tắt Telegram), giúp kéo dài thời lượng pin 350 mAh gấp 2–3 lần; nhấn đúp nút `BOOT` để đánh thức Wi-Fi.
  - **Công tắc gạt 2 dây `GPIO 3 ↔ GND` ưu tiên cao nhất**: Bật RTC Pull-up nội, debounce nhanh (`~40 ms`) và hiển thị màn hình tắt nguồn `<= 450 ms` rồi về **Deep Sleep** ngay cả khi đang giữa vòng lặp kết nối Wi-Fi (qua `smartDelayCheckSwitch()`). Tự động kích hoạt khi gạt nối `GND` hoặc bật từ App/Web, kèm cơ chế cứu hộ giữ `BOOT` khi nhấn `RST`.
- **Album / Bộ sưu tập dùng chung kho ảnh (`/albums.json`)**: Lưu danh sách tham chiếu tới các tệp ảnh sẵn có trên `LittleFS` (**0 KB nhân bản ảnh**), hỗ trợ tối đa 12 album / 64 ảnh mỗi album, chu kỳ chiếu & xáo trộn riêng từng album, tự động dọn đường dẫn khi xóa ảnh hoặc xóa FIFO.
- **Tăng tốc truyền ảnh**: Mở rộng bộ đệm stream `/photo` cho ảnh động `.pfa` và gắn header `Cache-Control: public, max-age=86400, immutable`.
- **Wi-Fi & Bảo mật (`wifi_mgr`, `web_routes`, `logic_core`)**:
  - Hoạt động ở chế độ đơn **SoftAP ngẫu nhiên (`Frame_XXXX`)** hoặc **Wi-Fi STA (`http://photoframe.local`)**, tự fallback về AP sau 45 giây nếu mất kết nối Wi-Fi.
  - Đặt `PORTAL_FAKE_INTERNET = 0` để Android hiển thị popup giữ kết nối ổn định thay vì tự ngắt.
  - Ghép đôi thiết bị bằng **QR Code + PIN 6 số** (khóa tối đa `5` lần nhập sai, lưu tối đa `10` thiết bị kiểu FIFO).
  - So sánh `X-Frame-Key` kiểu **constant-time**, cơ chế **Panic Lockout (HTTP `429` khóa 120s)** nếu dò key sai liên tiếp (`>= 10` lần/phút), và bắt buộc xác thực đối với **Wi-Fi OTA (`/api/ota`)** ở mọi chế độ cũng như toàn bộ API trên Wi-Fi STA.
- **Tiện ích thông minh**: Slideshow tự động (lưu trạng thái qua NVS), Ngủ đêm tự động theo giờ **NTP** (không chặn `loop()`), đồng hồ nhỏ góc màn hình (`HH:MM`), cập nhật Firmware không dây **OTA** có thanh tiến trình trực tiếp trên màn hình.
- **Điều khiển từ xa qua Telegram (`remote_mgr`)**: Đồng bộ ảnh & thiệp chữ từ Telegram (giới hạn Chat ID cho phép, nhường CPU hợp tác khi chờ TLS, chỉ tiến offset sau khi lưu file thành công và tự xóa FIFO nếu đầy Flash).

### Ứng dụng Flutter (`photoframe_app`) & Web Studio (`web_src/index.html`)
- **Song ngữ Việt / Anh (`VI / EN`) đồng bộ với khung ảnh**: Chuyển đổi ngôn ngữ tự động lưu `lang=vi|en` sang khung qua `POST /api/settings` và nhận lại từ `GET /api/gallery`.
- **Biên tập ảnh & Polaroid**: Cắt xoay tự do trên khung vuông `240×240`, bảng pha màu HSV/Hex tùy chọn, khung **Viền Polaroid**, viết chữ hoặc ký tên trực tiếp trên bàn vẽ tay 0px-slop, tách riêng trạng thái ghi chú có khung và không khung.
- **Bộ chọn góc xoay trực quan**: Thay dropdown chữ bằng 4 nút biểu tượng vuông có vạch cạnh trên + mũi tên xoay (`0° / 90° / 180° / 270°`) trên cả App và Web Studio.
- **Thư viện ảnh cache đĩa & Album / Bộ sưu tập**: Cache thumbnail xuống đĩa kèm khử trùng lặp request giúp tải ảnh tức thì; tạo/xóa **Album** (dùng chung kho ảnh — **0 KB nhân bản**), kéo-thả hoặc chạm gán ảnh, hẹn giờ chiếu & xáo trộn riêng từng album.
- **Mini GIF Studio**: Tách khung hình RGB từ GIF/WebP hoặc ghép `2–12` ảnh thành tệp `.pfa`, hỗ trợ zoom/pan/căn khung (`Top / Center / Bottom`), bộ lọc nhanh (*Rực rỡ* / *Vivid*, *Ấm áp*, *Vintage*, *Đen trắng*) và *IPS Deep Black*.
- **Thiệp lời nhắn 240×240 (`Sticky Note`) có xem trước trực tiếp**: Render xem trước khớp chuẩn `sticky_note_renderer.dart` (chữ Tiếng Việt có dấu & emoji, JPEG 4:4:4 sắc nét) trước khi gửi qua LAN hoặc Telegram.
- **Giao diện Studio tối có chiều sâu (`v2.5.1`)**: Bổ sung gradient bề mặt tinh tế, đổ bóng mềm, viền sáng cạnh trên và hiệu ứng phát sáng dịu trên thẻ đang chọn, khu vực kéo-thả Album và thẻ xoay màn hình.
- **Quản trị thiết bị**: Quét QR ghép đôi tự động nối Wi-Fi AP, nút **QR Wi-Fi** nhanh trên Web/App, cài đặt Wi-Fi, xoay màn, ngủ đêm NTP, bật **Eco Wi-Fi**, **hiệu chuẩn điện áp pin**, **cảnh báo pin yếu (`<= 15%`)**, thanh **tiến trình `%`** khi gửi ảnh/GIF & nạp **OTA qua Wi-Fi**.

---

## Sơ đồ phần cứng & Chân cắm (D1 S2 Mini)

| Thành phần / Tín hiệu | Chân ESP32-S2 | Ghi chú cấu hình (`include/config.h`) |
| :--- | :--- | :--- |
| **ST7789 SCLK** | `GPIO 12` | SPI2 (`20 MHz`, `TFT_USE_DMA = 0`) |
| **ST7789 MOSI (SDA)** | `GPIO 11` | SPI2 Data |
| **ST7789 CS** | `GPIO 13` | Chip Select |
| **ST7789 DC** | `GPIO 14` | Data / Command |
| **ST7789 RST** | `GPIO 15` | Reset màn hình |
| **ST7789 BL** | `GPIO 16` | Đèn nền PWM (`1 kHz`) |
| **ST7789 VCC** | `GPIO 4` + `GPIO 5` | Đấu chập song song 2 RTC GPIO (`GPIO_DRIVE_CAP_3`) để ngắt nguồn màn khi Deep Sleep |
| **Đọc Pin LiPo (ADC)** | `GPIO 1` | Cầu phân áp `2 × 10 kΩ (103)` với `BAT_DIVIDER_RATIO = 2.0128f` *(nếu nối trực tiếp pin 24/7 nên nâng lên `100 kΩ–220 kΩ` + tụ `100 nF` để giảm dòng rò)* |
| **Công tắc gạt nguồn** | `GPIO 3` ↔ `GND` | `MSK12C02` 2 dây, dùng `rtc_gpio_pullup_en` nội (`LOW` = Bật, hở = Ngủ sâu) |
| **Nút BOOT** | `GPIO 0` | Nhấn đơn = hiện `% pin` 5s; Nhấn đúp = mở Menu; Giữ khi bấm `RST` = mở khóa công tắc gạt |

---

## Kiến trúc hệ thống

```mermaid
flowchart LR
    App["Flutter App / Web Studio"] -- "HTTP LAN + X-Frame-Key" --> Web["web_routes.cpp"]
    App -- "Bot API HTTPS" --> TG["Telegram Bot Cloud"]
    TG -- "TLS Poll (Co-op)" --> Remote["remote_mgr.cpp"]
    Web --> Storage["storage_mgr.cpp (LittleFS)"]
    Remote --> Storage
    Web -- "OTA Update.h" --> Flash["ESP32-S2 Flash"]
    Main["main.cpp + logic_core.h"] --> Display["display_mgr.cpp (LovyanGFX)"]
    Main --> WiFi["wifi_mgr.cpp (Pure AP / STA)"]
    Main --> Power["power_mgr.cpp (ADC & Deep Sleep)"]
```

---

## Cấu trúc thư mục

```text
PhotoFrame/
├── ESP32S2_PhotoFrame_Modular/
│   ├── include/
│   │   ├── app_state.h         # Trạng thái dùng chung toàn hệ thống
│   │   ├── config.h            # Chân pin, Wi-Fi, giới hạn dung lượng & hiệu chuẩn pin
│   │   ├── display_mgr.h       # Driver ST7789 (LovyanGFX), NTP, OSD pin & PFA player
│   │   ├── logic_core.h        # Hàm thuần logic (pin %, ngủ đêm, phân quyền HTTP/OTA)
│   │   ├── power_mgr.h         # Nguồn màn hình, đọc ADC pin, công tắc gạt & Deep Sleep
│   │   ├── remote_mgr.h        # Telegram Bot Cloud relay & slash commands
│   │   ├── storage_mgr.h       # Quản lý ảnh trên LittleFS & xóa FIFO
│   │   ├── web_routes.h        # HTTP API, Upload & OTA streaming
│   │   ├── web_ui.h            # Web Studio nén Gzip dạng mảng PROGMEM
│   │   └── wifi_mgr.h          # SoftAP ngẫu nhiên, Pure STA, mDNS & nút BOOT
│   ├── src/                    # Mã nguồn C++ triển khai các module
│   ├── test/test_logic/        # Bộ unit test Unity cho logic_core.h
│   ├── tools/gen_web_ui.py     # Script nén Gzip web_src/index.html -> include/web_ui.h
│   ├── web_src/index.html      # Giao diện Web Studio gốc
│   └── platformio.ini          # Cấu hình PlatformIO (esp32-s2-saola-1, default.csv 4MB)
└── photoframe_app/
    ├── lib/
    │   ├── l10n/app_strings.dart
    │   ├── screens/            # home_screen.dart, qr_scanner_screen.dart
    │   ├── services/           # frame_api.dart, telegram_relay.dart, wifi_connector.dart
    │   ├── utils/              # image_processor.dart, sticky_note_renderer.dart
    │   ├── widgets/            # story_editor_card.dart, device_settings_card.dart
    │   └── main.dart
    └── test/                   # frame_api_test.dart, image_processor_test.dart, widget_test.dart
```

---

## Thao tác nhanh trên khung & Lệnh Telegram

| Thao tác nút `BOOT` (`GPIO 0`) | Chức năng |
| :--- | :--- |
| **Nhấn nhả 1 lần** (màn chính) | Trượt popup **`Pin: XX% (X.XXV)`** từ cạnh trên trong 5 giây (không nháy; khóa nhấn đơn suốt 5s popup hiện) rồi trượt lên |
| **Nhấn đúp 2 lần** (màn chính) | Tự bật lại Wi-Fi (nếu đang Eco) và mở **Menu hệ thống** 4 mục (`1. QR App` / `2. QR Wi-Fi` / `3. Xoa Key` / `4. Reset cai dat`) kèm thanh thông tin Wi-Fi |
| **Nhấn `< 400 ms`** (trong Menu / QR Wi-Fi) | Chuyển mục đang chọn; trong **QR Wi-Fi** sẽ trượt ngang mượt giữa Trang 1 (AP) → Trang 2 (Wi-Fi đã lưu nếu có) → đóng QR |
| **Nhấn giữ `>= 400 ms`** (trong Menu) | Hiện thanh tiến trình (tính `0%` từ `400 ms` tới `100%`) để mở QR App + PIN 6 số, mở QR Wi-Fi, xóa toàn bộ Key đã ghép đôi, hoặc Reset NVS (giữ ảnh) |
| **Nhấn `RST` + giữ `BOOT`** | Mở khóa tạm thời chế độ công tắc gạt `GPIO 3` (khi chưa hàn công tắc) |

| Lệnh Telegram | Tác dụng |
| :--- | :--- |
| `/help` | Xem danh sách lệnh hỗ trợ |
| `/status` | Báo phiên bản, Wi-Fi, `% pin` & điện áp, Eco Mode, số ảnh, dung lượng trống, giờ NTP |
| `/next` / `/prev` | Chuyển nhanh tới ảnh kế tiếp hoặc quay lại ảnh trước |
| `/bright <0-100>` | Chỉnh độ sáng màn hình (lưu NVS) |
| `/slide on \| off` | Bật hoặc tắt trình chiếu ảnh |
| `/rot <0\|90\|180\|270>` | Xoay chiều hiển thị màn hình |
| `/night on \| off` | Bật hoặc tắt chế độ Ngủ đêm NTP |
| `/reboot` | Khởi động lại khung ảnh từ xa |

---

## API HTTP nội bộ (`v2.5.1`)

| Endpoint | Method | Ghi chú |
| :--- | :--- | :--- |
| `/api/info` | `GET` | Thông tin công khai (AP SSID, trạng thái STA, `lang`) |
| `/api/gallery` | `GET` | Danh sách ảnh, dung lượng, pin, cài đặt, `lang`, `activeAlbumId` |
| `/api/settings` | `POST` | Lưu `rot`, `lang=vi\|en`, `clock`, `pwrSwitch`, `ecoMode`, `night`, `batCalMv` |
| `/api/albums` | `GET` | Trả về `{"activeAlbumId":"...","albums":[{"id","name","photos","slideSec","random"}]}` |
| `/api/albums/save` | `POST` | Lưu `/albums.json` nguyên tử (body JSON hoặc field `data`, tối đa `8192 B`, 12 album, 64 ảnh/album) |
| `/api/slideshow` | `POST` | Bật/tắt trình chiếu với `state`, `sec`, `random` và tham số tùy chọn `album=<id>` |
| `/api/qr?mode=app\|wifi\|off` | `POST` | Hiển thị QR ghép đôi App, QR Wi-Fi (Trang 1: AP, Trang 2: Wi-Fi đã lưu nếu có), hoặc tắt QR |
| `/photo?name=...` | `GET` | Trả ảnh JPEG/BMP hoặc frame 0 của `.pfa` kèm `Cache-Control: immutable` |

---

## Hướng dẫn Build, Test & Nạp Firmware

### 1. Firmware ESP32-S2 (PlatformIO)

```powershell
# (Tùy chọn) Nén lại Web UI sau khi sửa web_src/index.html
python ESP32S2_PhotoFrame_Modular\tools\gen_web_ui.py

# Biên dịch kiểm tra bộ Unit Test (Unity)
pio test -d ESP32S2_PhotoFrame_Modular --without-uploading --without-testing

# Nạp & chạy Unit Test trực tiếp trên mạch (tùy chọn)
pio test -d ESP32S2_PhotoFrame_Modular

# Build firmware.bin bản chạy chính thức
pio run -d ESP32S2_PhotoFrame_Modular

# Nạp lần đầu qua USB
pio run -d ESP32S2_PhotoFrame_Modular -t upload
```

> **Lưu ý khi nạp OTA qua Wi-Fi:** Từ bản `v2.2.0` trở lên, sau khi chạy `pio run`, lấy tệp `.pio\build\esp32-s2-saola-1\firmware.bin` nạp thẳng trong mục **Cập nhật Firmware qua Wi-Fi (OTA)** trên Flutter App hoặc Web Studio (yêu cầu đã ghép đôi QR/PIN).

### 2. Ứng dụng Android (Flutter)

```powershell
cd photoframe_app
flutter pub get
flutter analyze --no-pub
flutter test --no-pub
flutter build apk --debug --no-pub
```
