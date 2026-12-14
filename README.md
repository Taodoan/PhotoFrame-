# PhotoFrame Studio — Móc Khóa Ảnh Số ESP32-S2 (`v2.3.0`)

Khung ảnh số mini bỏ túi / móc khóa chạy pin sử dụng **Wemos D1 Mini ESP32-S2** (320 KB SRAM, 4 MB Flash) và màn hình IPS **ST7789 1.54" 240×240**, đi kèm **Ứng dụng Android (Flutter)** và **Web Studio nén Gzip** tích hợp ngay trên mạch.

---

## Tính năng chính

### Firmware ESP32-S2 (`ESP32S2_PhotoFrame_Modular`)
- **Hiển thị & Ảnh động (`.pfa`)**: Giải mã JPEG, BMP và chuỗi ảnh động **PFA1** (tới 24 frame), giữ mở handle `LittleFS` liên tục giúp lật frame mượt và không giật lag.
- **Tối ưu tấm nền IPS**: Tinh chỉnh `GAMSET` + `VCOMS` (*IPS Deep Black*), điều chỉnh độ sáng PWM theo đường cong gamma, xoay màn hình `0° / 90° / 180° / 270°`.
- **Quản lý nguồn Móc khóa chạy Pin (`power_mgr`)**:
  - Cấp nguồn `VCC` màn hình qua cặp **GPIO 4 + GPIO 5** đấu song song dòng cao (`GPIO_DRIVE_CAP_3`) để ngắt hoàn toàn màn hình khi ngủ.
  - Đọc điện áp & `% pin` LiPo qua cầu phân áp trên **GPIO 1**, tự phát hiện khi chưa gắn trở phân áp.
  - Hỗ trợ công tắc gạt 2 dây trên **GPIO 3 ↔ GND** (bật RTC Pull-up nội) đưa chip về **Deep Sleep** tiêu thụ vài chục µA (tắt Wi-Fi, gửi lệnh ngủ `0x28` / `0x10` cho ST7789, khóa `rtc_gpio_hold_en`). Tự động kích hoạt khi gạt nối `GND` hoặc bật từ App/Web, kèm cơ chế cứu hộ giữ `BOOT` khi nhấn `RST`.
- **Wi-Fi & Bảo mật (`wifi_mgr`, `web_routes`, `logic_core`)**:
  - Hoạt động ở chế độ đơn **SoftAP ngẫu nhiên (`Frame_XXXX`)** hoặc **Wi-Fi STA (`http://photoframe.local`)**, tự fallback về AP sau 45 giây nếu mất mạng nhà.
  - Đặt `PORTAL_FAKE_INTERNET = 0` để Android hiển thị popup giữ kết nối ổn định thay vì tự ngắt.
  - Ghép đôi thiết bị bằng **QR Code + PIN 6 số** (khóa tối đa `5` lần nhập sai, lưu tối đa `10` thiết bị kiểu FIFO).
  - Bắt buộc xác thực `X-Frame-Key` đối với **Wi-Fi OTA (`/api/ota`)** ở mọi chế độ và đối với toàn bộ API khi đang dùng Wi-Fi STA.
- **Tiện ích thông minh**: Slideshow tự động (lưu trạng thái qua NVS), Ngủ đêm tự động theo giờ **NTP** (không chặn `loop()`), đồng hồ nhỏ góc màn hình (`HH:MM`), cập nhật Firmware không dây **OTA** có thanh tiến trình trực tiếp trên màn hình.
- **Điều khiển từ xa qua Telegram (`remote_mgr`)**: Đồng bộ ảnh & thiệp chữ từ Telegram (giới hạn Chat ID cho phép, nhường CPU hợp tác khi chờ TLS, chỉ tiến offset sau khi lưu file thành công và tự xóa FIFO nếu đầy Flash).

### Ứng dụng Flutter (`photoframe_app`) & Web Studio (`web_src/index.html`)
- **Song ngữ Việt / Anh (`VI / EN`)** đầy đủ.
- **Biên tập ảnh & Polaroid**: Cắt xoay tự do trên khung vuông `240×240`, bảng pha màu HSV/Hex tùy chọn, khung **Viền Polaroid**, viết chữ hoặc ký tên trực tiếp trên bàn vẽ tay 0px-slop, tách riêng trạng thái ghi chú có khung và không khung.
- **Mini GIF Studio**: Tách khung hình RGB từ GIF/WebP hoặc ghép `2–12` ảnh thành tệp `.pfa`, hỗ trợ zoom/pan/căn khung (`Top / Center / Bottom`), bộ lọc nhanh (*Anime rực rỡ*, *Ấm áp*, *Vintage*, *Đen trắng*) và *IPS Deep Black*.
- **Thiệp lời nhắn 240×240 (`Sticky Note`)**: Render sẵn chữ Tiếng Việt có dấu & emoji thành ảnh JPEG 4:4:4 sắc nét để gửi qua LAN hoặc Telegram.
- **Quản trị thiết bị**: Quét QR ghép đôi tự động nối Wi-Fi AP, cài đặt Wi-Fi nhà, xoay màn, ngủ đêm NTP, xem `% pin` / trạng thái công tắc `GPIO 3`, và chọn file `.bin` nạp **OTA qua Wi-Fi**.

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
| **Nhấn nhả 1 lần** (màn chính) | Hiện thanh trạng thái **`Pin: XX% (X.XXV)`** trong 5 giây |
| **Nhấn đúp 2 lần** (màn chính) | Mở **Menu hệ thống** (`[1. QR Ket noi App]` / `[2. Xoa Key]`) |
| **Nhấn 1 lần** (trong Menu) | Chuyển mục đang chọn (hoặc đóng QR nếu đang mở QR) |
| **Nhấn giữ 3 giây** (trong Menu) | Xác nhận mở mã QR + PIN 6 số, hoặc xóa toàn bộ Key đã ghép đôi |
| **Nhấn `RST` + giữ `BOOT`** | Mở khóa tạm thời chế độ công tắc gạt `GPIO 3` (khi chưa hàn công tắc) |

| Lệnh Telegram | Tác dụng |
| :--- | :--- |
| `/help` | Xem danh sách lệnh hỗ trợ |
| `/status` | Báo phiên bản, Wi-Fi, `% pin` & điện áp, số ảnh, dung lượng trống, giờ NTP |
| `/bright <0-100>` | Chỉnh độ sáng màn hình (lưu NVS) |
| `/slide on \| off` | Bật hoặc tắt trình chiếu ảnh |
| `/rot <0\|90\|180\|270>` | Xoay chiều hiển thị màn hình |
| `/night on \| off` | Bật hoặc tắt chế độ Ngủ đêm NTP |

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
