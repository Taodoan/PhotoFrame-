#pragma once
#include <Arduino.h>
#include <WebServer.h>
#include <DNSServer.h>
#include <Preferences.h>

enum QrMode { QR_NONE = 0, QR_APP_PAIR = 1 };
enum BootMenuState { MENU_NONE = 0, MENU_QR_APP = 1, MENU_RESET_KEYS = 2 };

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
extern volatile bool triggerQrClose;
extern volatile bool triggerPairSuccess;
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
