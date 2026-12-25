/*
  ESP32-S2 PhotoFrame Modular (Dual-Compatible: PlatformIO & Arduino IDE)
  - Kiến trúc chia module gọn nhẹ:
      config.h        : Chân Pin, SPI, Wi-Fi, Hằng số hệ thống
      app_state.h     : Biến trạng thái dùng chung
      display_mgr.*   : LovyanGFX ST7789, Deep Black, PWM Fade, QR Code
      storage_mgr.*   : LittleFS & quản lý file ảnh
      wifi_mgr.*      : SoftAP Random, Wi-Fi (STA + mDNS), nút BOOT
      web_ui.h        : Giao diện Web Studio (PROGMEM)
      web_routes.*    : Các HTTP API & xử lý Upload
*/

#include <Arduino.h>
#include <WiFi.h>
#include <LittleFS.h>
#include <esp_system.h>
#include "config.h"
#include "app_state.h"
#include "display_mgr.h"
#include "storage_mgr.h"
#include "wifi_mgr.h"
#include "web_routes.h"
#include "remote_mgr.h"
#include "power_mgr.h"

// Định nghĩa các biến trạng thái toàn cục
WebServer server(80);
DNSServer dnsServer;
Preferences prefs;

String activeFile = "";
String pendingDisplayFile = "";
bool triggerDisplayNow = false;
bool slideshowEnabled = false;
bool slideshowRandom = false;
uint16_t slideshowSec = 5;
uint32_t slideshowIntervalMs = 5000;
uint32_t lastSlideshowAt = 0;
uint8_t currentBrightness = 80;
String activeAlbumId = "";
bool uiLangEn = false;

String apSsid = "";
String apPass = "";
String staSsid = "";
String staPass = "";
bool staConnected = false;
bool apRunning = false;
bool mdnsRunning = false;
bool dnsPortalRunning = false;
bool pendingWifiConnect = false;

BootMenuState bootMenuState = MENU_NONE;
uint32_t bootMenuAt = 0;
volatile QrMode qrMode = QR_NONE;
volatile int pendingQrMode = -1;
volatile bool triggerQrClose = false;
volatile bool triggerPairSuccess = false;
uint8_t wifiQrPage = 0;
bool tempApForQr = false;
uint32_t qrShownAt = 0;
static uint32_t pairSuccessUntil = 0;
String currentPairPin = "";
uint8_t pairPinFailCount = 0;
String pairedKeysRaw = "";

bool remoteEnabled = false;
bool isRemoteBusy = false;
String tgBotToken = "";
String tgChatId = "";
int64_t tgUpdateOffset = 0;
volatile bool triggerRemotePollNow = false;
String remoteLastStatus = "Chua kiem tra";

uint8_t displayRotation = 0;
bool nightModeEnabled = false;
uint16_t nightStartMin = 1380;
uint16_t nightEndMin = 390;
uint8_t nightBrightPct = 0;
bool isNightDimActive = false;
bool clockOverlayEnabled = false;
uint32_t pendingRebootAt = 0;
uint32_t batteryOverlayUntil = 0;
bool powerSwitchArmed = false;
uint32_t powerSwitchGraceUntil = 0;
bool isDisplayReady = false;
bool isOtaInProgress = false;

float batDividerRatio = BAT_DIVIDER_RATIO;
bool ecoModeEnabled = false;
uint16_t ecoIdleMin = DEFAULT_ECO_IDLE_MIN;
bool wifiEcoSleeping = false;
uint32_t lastActivityAt = 0;
uint8_t authFailCount = 0;
uint32_t authFailWindowStart = 0;
uint32_t authLockedUntil = 0;

static uint32_t lastNightCheckAt = 0;
static uint8_t lastClockBadgeMin = 255;

static void tickNightModeAndClock() {
  uint32_t now = millis();
  if (now - lastNightCheckAt < 2000UL) return;
  lastNightCheckAt = now;

  if (evaluateNightModeNow()) {
    if (!isBatteryOverlayVisible() && bootMenuState == MENU_NONE && qrMode == QR_NONE) {
      smoothBacklightTo(getEffectiveBrightness(), 180);
    }
    if (!isNightDimActive && clockOverlayEnabled &&
        bootMenuState == MENU_NONE && qrMode == QR_NONE && !isAnimationPlaying()) {
      drawCornerClockBadge();
    }
  }

  if (clockOverlayEnabled && !isNightDimActive &&
      bootMenuState == MENU_NONE && qrMode == QR_NONE && !isAnimationPlaying()) {
    uint8_t hh = 0, mm = 0;
    if (getSyncedTimeHm(hh, mm) && mm != lastClockBadgeMin) {
      lastClockBadgeMin = mm;
      drawCornerClockBadge();
    }
  }
}

void setup() {
  Serial.begin(115200);
  delay(80);
  pinMode(BUTTON_BOOT_PIN, INPUT_PULLUP);

  // 1. Khôi phục cấu hình từ NVS (mở sớm để kiểm tra cờ công tắc gạt nguồn GPIO 3 & Calib pin)
  prefs.begin("photoframe", false);
  powerSwitchArmed = prefs.getBool("pwr_sw", false);
  batDividerRatio = prefs.getFloat("bat_ratio", BAT_DIVIDER_RATIO);
  if (isnan(batDividerRatio) || batDividerRatio < 1.50f || batDividerRatio > 3.00f) {
    batDividerRatio = BAT_DIVIDER_RATIO;
  }
  ecoModeEnabled = prefs.getBool("eco_en", false);
  ecoIdleMin = prefs.getUShort("eco_min", DEFAULT_ECO_IDLE_MIN);
  if (ecoIdleMin < 1 || ecoIdleMin > 60) {
    ecoIdleMin = DEFAULT_ECO_IDLE_MIN;
  }
  initPowerAndDisplayRails();

  currentBrightness = prefs.getUChar("bright", 80);
  activeFile = prefs.getString("active", "");
  slideshowSec = prefs.getUShort("slide_sec", 5);
  if (slideshowSec < 3 || slideshowSec > 600) slideshowSec = 5;
  slideshowIntervalMs = (uint32_t)slideshowSec * 1000UL;
  slideshowRandom = prefs.getBool("slide_rnd", false);
  activeAlbumId = prefs.getString("slide_alb", "");
  String savedLang = prefs.getString("lang", "vi");
  uiLangEn = (savedLang == "en");
  staSsid = prefs.getString("sta_ssid", "");
  staPass = prefs.getString("sta_pass", "");
  apSsid = prefs.getString("ap_ssid", "");
  apPass = prefs.getString("ap_pass", "");
  pairedKeysRaw = prefs.getString("paired_keys", "");
  remoteEnabled = prefs.getBool("tg_enable", false);
  tgBotToken = prefs.getString("tg_token", "");
  tgChatId = prefs.getString("tg_chat", "");
  tgUpdateOffset = prefs.getLong64("tg_offset", 0);
  bool savedSlide = prefs.getBool("slide", false);
  displayRotation = prefs.getUChar("rot", 0) % 4;
  nightModeEnabled = prefs.getBool("night_en", false);
  nightStartMin = prefs.getUShort("night_sm", 1380);
  if (nightStartMin >= 1440) nightStartMin = 1380;
  nightEndMin = prefs.getUShort("night_em", 390);
  if (nightEndMin >= 1440) nightEndMin = 390;
  nightBrightPct = prefs.getUChar("night_br", 0);
  if (nightBrightPct > 30) nightBrightPct = 30;
  clockOverlayEnabled = prefs.getBool("clk_ovl", false);
  if (apSsid.isEmpty() || apPass.length() < 8) {
    generateRandomAP(true);
  }
  slideshowEnabled = false;

  // 2. Khởi tạo màn hình + Deep Black
  initDisplay();

  // 3. Khởi tạo LittleFS & chọn ảnh đầu tiên
  if (!initStorage()) {
    while (true) delay(1000);
  }
  if (LittleFS.exists("/upload.tmp")) {
    LittleFS.remove("/upload.tmp");
  }
  if (LittleFS.exists("/albums.tmp")) {
    LittleFS.remove("/albums.tmp");
  }
  std::vector<String> photos = listPhotos();
  if (activeFile.isEmpty() || !LittleFS.exists(activeFile)) {
    activeFile = photos.empty() ? String("") : photos.front();
    if (!activeFile.isEmpty()) prefs.putString("active", activeFile);
  }
  if (savedSlide && getSlideshowPhotoPool().size() >= 2) {
    slideshowEnabled = true;
  } else {
    slideshowEnabled = false;
    if (savedSlide) {
      prefs.putBool("slide", false);
    }
  }

  // 4. Khởi tạo Wi-Fi (AP + STA + mDNS) & Web Server
  initWiFiAndPortal();
  setupWebRoutes();

  if (!staConnected && staSsid.isEmpty()) {
    showNetworkSplash(tr("Che do Phat Wi-Fi", "AP Hotspot Mode"), apSsid.c_str(), TFT_CYAN);
    smartDelayCheckSwitch(1500);
  }

  // 5. Hiển thị ảnh hiện tại
  if (!activeFile.isEmpty() && LittleFS.exists(activeFile)) {
    renderPhoto(activeFile, true, false);
  } else {
    showStatus(tr("San sang", "Frame Ready"), TFT_GREEN);
  }
  lastSlideshowAt = millis();
  lastActivityAt = millis();
}

void loop() {
  checkPowerSwitch();
  checkBootButton();
  checkWiFiWatchdog();
  checkWifiEcoMode();

  if (!wifiEcoSleeping) {
    if (dnsPortalRunning) {
      dnsServer.processNextRequest();
    }
    server.handleClient();
  }

  if (triggerPairSuccess) {
    triggerPairSuccess = false;
    qrMode = QR_NONE;
    bootMenuState = MENU_NONE;
    currentPairPin = "";
    pairPinFailCount = 0;
    showStatus(tr("Ghep doi OK!", "Paired OK!"), TFT_GREEN);
    pairSuccessUntil = millis() + 900;
  }

  if (pairSuccessUntil > 0 && (int32_t)(millis() - pairSuccessUntil) >= 0) {
    pairSuccessUntil = 0;
    if (!activeFile.isEmpty() && LittleFS.exists(activeFile)) {
      renderPhoto(activeFile, false, true);
    } else {
      showStatus(tr("San sang", "Frame Ready"), TFT_GREEN);
    }
  }

  if (pendingQrMode >= 0) {
    int modeToOpen = pendingQrMode;
    pendingQrMode = -1;
    if (modeToOpen == QR_WIFI) {
      drawWifiQrScreen(0);
    } else if (modeToOpen == QR_APP_PAIR) {
      drawAppPairQrScreen();
    }
  }

  if (triggerQrClose) {
    triggerQrClose = false;
    closeQrAndRestore();
  }

  if (qrMode != QR_NONE && (millis() - qrShownAt >= QR_TIMEOUT_MS)) {
    closeQrAndRestore();
  }

  if (pendingWifiConnect) {
    pendingWifiConnect = false;
    connectHomeWiFi(8000);
    if (!activeFile.isEmpty() && LittleFS.exists(activeFile)) {
      renderPhoto(activeFile, false, true);
    } else {
      showStatus(tr("San sang", "Frame Ready"), TFT_GREEN);
    }
  }

  if (triggerDisplayNow && pendingDisplayFile.length() > 0) {
    triggerDisplayNow = false;
    renderPhoto(pendingDisplayFile, false, true);
    pendingDisplayFile = "";
  }

  if (bootMenuState == MENU_NONE && qrMode == QR_NONE) {
    if (batteryOverlayUntil > 0 && (int32_t)(millis() - batteryOverlayUntil) >= 0) {
      hideBatteryOverlaySmooth();
    }
    tickNightModeAndClock();
    tickAnimation();
    if (!wifiEcoSleeping) {
      tickRemoteSync();
    }
  }

  if (pendingRebootAt > 0 && (int32_t)(millis() - pendingRebootAt) >= 0) {
    pendingRebootAt = 0;
    delay(80);
    ESP.restart();
  }

  if (bootMenuState == MENU_NONE && qrMode == QR_NONE && !isBatteryOverlayVisible() && slideshowEnabled && (millis() - lastSlideshowAt >= slideshowIntervalMs)) {
    lastSlideshowAt = millis();
    std::vector<String> photos = getSlideshowPhotoPool();
    if (photos.size() >= 2) {
      size_t nextIdx = 0;
      if (slideshowRandom) {
        nextIdx = esp_random() % photos.size();
        if (photos[nextIdx] == activeFile) {
          nextIdx = (nextIdx + 1) % photos.size();
        }
      } else {
        for (size_t i = 0; i < photos.size(); ++i) {
          if (photos[i] == activeFile) {
            nextIdx = (i + 1) % photos.size();
            break;
          }
        }
      }
      activeFile = photos[nextIdx];
      renderPhoto(activeFile, false, true);
    } else {
      slideshowEnabled = false;
      prefs.putBool("slide", false);
    }
  }

  delay(1);
}
