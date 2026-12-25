#pragma once

// ---------------- CẤU HÌNH PHẦN CỨNG & CHÂN PIN ----------------
#define TFT_SCLK_PIN    12
#define TFT_MOSI_PIN    11
#define TFT_MISO_PIN    -1
#define TFT_DC_PIN      14
#define TFT_CS_PIN      13
#define TFT_RST_PIN     15
#define TFT_BL_PIN      16
#define BUTTON_BOOT_PIN 0
#define BOOT_HOLD_THRESHOLD_MS 400UL // Nguong xac nhan nhan giu (0..399ms = click, >=400ms = giu)
#define BOOT_HOLD_MS           3000UL // Tong thoi gian giu (400ms + 2600ms chay thanh = 3000ms)
#define MENU_TIMEOUT_MS 15000      // Tự thoát menu sau 15 giây nếu không thao tác

// ---------------- TINH CHỈNH SPI ----------------
#define TFT_SPI_FREQ    20000000   // 20 MHz ổn định trên dây jumper (có thể tăng 40000000 nếu dây ngắn)
#define TFT_USE_DMA     0          // 0 = tắt DMA khi chạy chung Wi-Fi

// ---------------- CHẾ ĐỘ PORTAL & WI-FI ----------------
#define PORTAL_FAKE_INTERNET 0     // 0 = trung thực báo không có Internet để Android hiện popup giữ kết nối ổn định, không tự đá văng
#define AP_TX_POWER        WIFI_POWER_11dBm    // Công suất phát AP 11 dBm ổn định (tăng lên WIFI_POWER_15dBm nếu sóng yếu)
#define STA_TX_POWER       WIFI_POWER_19_5dBm  // Cong suat toi da khi bat Wi-Fi
#define WIFI_SSID       "ESP32S2_Frame"
#define WIFI_PASS       "12345678"
#define MDNS_HOSTNAME   "photoframe"
#define DNS_PORT        53

// ---------------- LƯU TRỮ & HỆ THỐNG ----------------
#define PHOTO_PREFIX       "/photo_"
#define MAX_UPLOAD_SIZE    (300 * 1024)
#define FS_SAFETY_MARGIN   (24 * 1024)
#define FORMAT_FS_ON_FAIL  1
#define QR_TIMEOUT_MS      90000
#define MAX_PIN_ATTEMPTS   5
#define MAX_PAIRED_DEVICES 10

// ---------------- PHASE 2, 3 & 4: OTA, NTP NIGHT MODE, PIN, ECO WI-FI & BẢO MẬT ----------------
#define FW_VERSION           "2.5.1"
#define MAX_ALBUMS_JSON      8192
#define MAX_ALBUMS           12
#define MAX_PHOTOS_PER_ALBUM 64
#define POWER_SWITCH_OFF_DEBOUNCE_MS 40UL
#define POWER_SWITCH_OFF_SPLASH_MS   300UL
#define NTP_GMT_OFFSET_SEC   (7L * 3600L)
#define MAX_OTA_SIZE         1310720UL
#define DEFAULT_ECO_IDLE_MIN 5
#define AUTH_MAX_FAILS       10
#define AUTH_FAIL_WINDOW_MS  60000UL
#define AUTH_LOCKOUT_MS      120000UL

// Cấu hình phần cứng Móc khóa chạy Pin (an toàn khi chưa hàn linh kiện)
#define TFT_VCC_PIN_1       4          // 2 chân RTC GPIO đấu song song cấp VCC cho màn ST7789 (40mA drive/chân)
#define TFT_VCC_PIN_2       5
#define BAT_ADC_PIN         1          // Chân ADC1 đọc cầu phân áp (2x 103 = 10k + 10k) từ cực dương Pin LiPo
#define BAT_DIVIDER_RATIO   2.0128f    // Hiệu chuẩn thực tế từ 3.925V -> 1.950V qua 2 trở 103
#define BAT_OVERLAY_MS      5000UL     // Hiện % pin 5 giây khi nhấn nhả 1 lần nút BOOT
#define BOOT_DBLCLICK_MS    320UL      // Khoảng nhận diện nhấn đúp (2 lần) nút BOOT để vào Menu
#define POWER_SWITCH_ENABLE 1          // Công tắc gạt nguồn (GPIO 3 nối GND = Bật, hở mạch = Ngủ sâu Deep Sleep)
#define POWER_SWITCH_PIN    3          // Chân RTC GPIO nối công tắc gạt xuống GND (dùng sẵn RTC Pull-up nội)
