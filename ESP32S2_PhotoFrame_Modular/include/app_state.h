#pragma once
#include <Arduino.h>
#include <WebServer.h>
#include <DNSServer.h>
#include <Preferences.h>

enum QrMode { QR_NONE = 0, QR_APP_PAIR = 1, QR_WIFI = 2 };
enum BootMenuState {
  MENU_NONE = 0,
  MENU_QR_APP = 1,
  MENU_QR_WIFI = 2,
  MENU_RESET_KEYS = 3,
  MENU_FACTORY_RESET = 4
};

extern WebServer server;
extern DNSServer dnsServer;
extern Preferences prefs;

// Trạng thái ảnh & trình chiếu
extern String activeFile;
extern String pendingDisplayFile;
extern bool triggerDisplayNow;
extern bool slideshowEnabled;
extern bool slideshowRandom;
extern uint16_t slideshowSec;
extern uint32_t slideshowIntervalMs;
extern uint32_t lastSlideshowAt;
extern uint8_t currentBrightness;
extern String activeAlbumId;
extern bool uiLangEn;

inline const char *tr(const char *vi, const char *en) {
  return uiLangEn ? en : vi;
}

// Trạng thái Wi-Fi AP & STA (Chỉ chạy 1 chế độ tại 1 thời điểm: STA ưu tiên, AP dự phòng)
extern String apSsid;
extern String apPass;
extern String staSsid;
extern String staPass;
extern bool staConnected;
extern bool apRunning;
extern bool mdnsRunning;
extern bool dnsPortalRunning;
extern bool pendingWifiConnect;

// Trạng thái Menu & QR Pairing & Bảo mật
extern BootMenuState bootMenuState;
extern uint32_t bootMenuAt;
extern volatile QrMode qrMode;
extern volatile int pendingQrMode;
extern volatile bool triggerQrClose;
extern volatile bool triggerPairSuccess;
extern uint8_t wifiQrPage;
extern bool tempApForQr;
extern uint32_t qrShownAt;
extern String currentPairPin;
extern uint8_t pairPinFailCount;
extern String pairedKeysRaw; // Danh sách deviceKey đã ghép đôi (ngăn cách bởi '\n')

// Trạng thái nhận ảnh & lời nhắn từ xa qua Internet (Telegram Bot Relay)
extern bool remoteEnabled;
extern bool isRemoteBusy;
extern String tgBotToken;
extern String tgChatId;
extern int64_t tgUpdateOffset;
extern volatile bool triggerRemotePollNow;
extern String remoteLastStatus;

// Xoay màn hình, Chế độ Ngủ đêm NTP, Đồng hồ góc & Khởi động lại OTA
extern uint8_t displayRotation;     // 0..3 -> 0°, 90°, 180°, 270°
extern bool nightModeEnabled;
extern uint16_t nightStartMin;      // Phút trong ngày (0..1439), mặc định 23:00 = 1380
extern uint16_t nightEndMin;        // Phút trong ngày (0..1439), mặc định 06:30 = 390
extern uint8_t nightBrightPct;      // Độ sáng khi ngủ đêm (0..30%)
extern bool isNightDimActive;
extern bool clockOverlayEnabled;
extern uint32_t pendingRebootAt;
extern uint32_t batteryOverlayUntil;
extern bool powerSwitchArmed;       // Tự kích hoạt khi phát hiện GPIO 3 kéo GND hoặc bật từ App/Web
extern uint32_t powerSwitchGraceUntil;
extern bool isDisplayReady;
extern bool isOtaInProgress;

// Phase 4: Calib Pin, Eco Wi-Fi Auto-Off & Panic Rate-Limit
extern float batDividerRatio;
extern bool ecoModeEnabled;
extern uint16_t ecoIdleMin;
extern bool wifiEcoSleeping;
extern uint32_t lastActivityAt;
extern uint8_t authFailCount;
extern uint32_t authFailWindowStart;
extern uint32_t authLockedUntil;
