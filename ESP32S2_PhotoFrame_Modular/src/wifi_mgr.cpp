#include "wifi_mgr.h"
#include "config.h"
#include "app_state.h"
#include "display_mgr.h"
#include "power_mgr.h"
#include "logic_core.h"
#include <WiFi.h>
#include <ESPmDNS.h>
#include <esp_system.h>
#include <esp32-hal-cpu.h>

static uint32_t staLostSince = 0;

void touchNetworkActivity() {
  lastActivityAt = millis();
}

void resetAuthLockout() {
  authFailCount = 0;
  authFailWindowStart = 0;
  authLockedUntil = 0;
}

void enterWifiEcoSleep() {
  if (wifiEcoSleeping) return;
  Serial.println("[Eco] Khong co truy cap lau -> Tat Wi-Fi & ha xung CPU 80MHz de tiet kiem pin");
  if (dnsPortalRunning) {
    dnsServer.stop();
    dnsPortalRunning = false;
  }
  if (mdnsRunning) {
    MDNS.end();
    mdnsRunning = false;
  }
  if (apRunning) {
    WiFi.softAPdisconnect(true);
    apRunning = false;
  }
  WiFi.disconnect(true, false);
  WiFi.mode(WIFI_OFF);
  staConnected = false;
  staLostSince = 0;
  wifiEcoSleeping = true;
  setCpuFrequencyMhz(80);
}

void wakeWifiFromEcoSleep() {
  if (!wifiEcoSleeping) return;
  Serial.println("[Eco] Thuc day tu Eco Mode -> Khoi phuc CPU 240MHz & Wi-Fi...");
  setCpuFrequencyMhz(240);
  wifiEcoSleeping = false;
  touchNetworkActivity();
  initWiFiAndPortal();
}

void checkWifiEcoMode() {
  if (!ecoModeEnabled || wifiEcoSleeping) return;
  if (remoteEnabled || isOtaInProgress || isRemoteBusy) return;
  if (bootMenuState != MENU_NONE || qrMode != QR_NONE) return;
  uint32_t idleLimitMs = (uint32_t)ecoIdleMin * 60000UL;
  if (millis() - lastActivityAt >= idleLimitMs) {
    enterWifiEcoSleep();
  }
}

void generateRandomAP(bool saveNvs) {
  const char charset[] = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";
  char suffix[5];
  for (int i = 0; i < 4; ++i) {
    suffix[i] = charset[esp_random() % (sizeof(charset) - 1)];
  }
  suffix[4] = '\0';
  apSsid = String("Frame_") + suffix;

  char passBuf[9];
  for (int i = 0; i < 8; ++i) {
    passBuf[i] = charset[esp_random() % (sizeof(charset) - 1)];
  }
  passBuf[8] = '\0';
  apPass = String(passBuf);

  if (saveNvs) {
    prefs.putString("ap_ssid", apSsid);
    prefs.putString("ap_pass", apPass);
  }
  Serial.printf("[AP] Random AP -> SSID: %s | PASS: %s\n", apSsid.c_str(), apPass.c_str());
}

void startPureAPMode() {
  if (dnsPortalRunning) {
    dnsServer.stop();
    dnsPortalRunning = false;
  }
  if (mdnsRunning) {
    MDNS.end();
    mdnsRunning = false;
  }

  staConnected = false;
  WiFi.disconnect(true, false);
  delay(50);
  WiFi.mode(WIFI_AP);
  WiFi.setSleep(false);

  bool apOk = WiFi.softAP(apSsid.c_str(), apPass.c_str(), 1, 0, 2);
  WiFi.setTxPower(AP_TX_POWER);
  apRunning = apOk;

  IPAddress apIP = WiFi.softAPIP();
  if (apOk) {
    dnsServer.setErrorReplyCode(DNSReplyCode::NoError);
    dnsServer.start(DNS_PORT, "*", apIP);
    dnsPortalRunning = true;
  }
  Serial.printf("[WiFi] Pure AP Mode -> %s | SSID: %s | IP: %s | DNS: %s\n",
                apOk ? "OK" : "FAIL", apSsid.c_str(), apIP.toString().c_str(),
                dnsPortalRunning ? "ON" : "OFF");
}

void initWiFiAndPortal() {
  WiFi.persistent(false);
  WiFi.onEvent([](WiFiEvent_t e, WiFiEventInfo_t info) {
    if (e == ARDUINO_EVENT_WIFI_AP_STACONNECTED)    Serial.println("[AP] Client connected");
    if (e == ARDUINO_EVENT_WIFI_AP_STADISCONNECTED) Serial.println("[AP] Client disconnected");
    if (e == ARDUINO_EVENT_WIFI_AP_STAIPASSIGNED)   Serial.println("[AP] Client got IP");
  });

  // Uu tien 1: Neu da cai Wi-Fi -> Chay THUAN WIFI_STA (khong bat AP de khong lag)
  if (!staSsid.isEmpty()) {
    if (connectHomeWiFi(9000)) {
      return;
    }
  }

  // Du phong: Chua cai Wi-Fi hoac khong ket noi duoc -> Bat THUAN WIFI_AP
  startPureAPMode();
}

bool connectHomeWiFi(uint32_t timeoutMs) {
  if (staSsid.isEmpty()) return false;

  Serial.printf("[WiFi] Dang ket noi Wi-Fi (Pure STA): %s ...\n", staSsid.c_str());
  showNetworkSplash(tr("Dang ket noi", "Connecting"), tr("Wi-Fi...", "Wi-Fi..."), TFT_YELLOW);

  if (dnsPortalRunning) {
    dnsServer.stop();
    dnsPortalRunning = false;
  }
  if (apRunning) {
    WiFi.softAPdisconnect(true);
    apRunning = false;
  }

  WiFi.mode(WIFI_STA);
  WiFi.setSleep(false);
  WiFi.setAutoReconnect(true);
  WiFi.setScanMethod(WIFI_ALL_CHANNEL_SCAN);       // Quét đủ mọi kênh để tìm đúng router
  WiFi.setSortMethod(WIFI_CONNECT_AP_BY_SIGNAL);   // Ưu tiên node Mesh/Router có sóng mạnh nhất
  WiFi.setTxPower(STA_TX_POWER);                   // Phát tối đa 19.5dBm
  WiFi.begin(staSsid.c_str(), staPass.c_str());

  uint32_t startAt = millis();
  while (WiFi.status() != WL_CONNECTED && (millis() - startAt < timeoutMs)) {
    smartDelayCheckSwitch(200);
    Serial.print(".");
  }
  Serial.println();

  if (WiFi.status() == WL_CONNECTED) {
    staConnected = true;
    apRunning = false;
    staLostSince = 0;
    WiFi.setTxPower(STA_TX_POWER);

    IPAddress staIP = WiFi.localIP();
    Serial.printf("[WiFi] Da ket noi STA! IP: %s\n", staIP.toString().c_str());

    if (mdnsRunning) MDNS.end();
    if (MDNS.begin(MDNS_HOSTNAME)) {
      MDNS.addService("http", "tcp", 80);
      mdnsRunning = true;
      Serial.printf("[mDNS] San sang tai: http://%s.local\n", MDNS_HOSTNAME);
    }

    // Đồng bộ giờ mạng NTP không chặn (phục vụ Ngủ đêm & Đồng hồ góc màn hình)
    configTime(NTP_GMT_OFFSET_SEC, 0, "pool.ntp.org", "time.google.com", "time.cloudflare.com");

    String subLine = String(MDNS_HOSTNAME) + ".local";
    showNetworkSplash(tr("Da ket noi Wi-Fi", "Wi-Fi Connected"), subLine.c_str(), TFT_GREEN);
    smartDelayCheckSwitch(2200);
    return true;
  } else {
    Serial.println("[WiFi] Ket noi STA that bai! Chuyen sang Pure AP.");
    startPureAPMode();
    showNetworkSplash(tr("Che do Phat Wi-Fi", "AP Hotspot Mode"), apSsid.c_str(), TFT_CYAN);
    smartDelayCheckSwitch(1500);
    return false;
  }
}

void checkWiFiWatchdog() {
  if (wifiEcoSleeping) return;
  // Neu dang o che do STA ma rot mang Wi-Fi qua 45 giay -> tu dong bat lai AP du phong
  if (!apRunning && !staSsid.isEmpty()) {
    if (WiFi.status() == WL_CONNECTED) {
      staConnected = true;
      staLostSince = 0;
    } else {
      staConnected = false;
      if (staLostSince == 0) {
        staLostSince = millis();
      } else if (millis() - staLostSince >= 45000) {
        Serial.println("[WiFi] Mat mang Wi-Fi >45s -> Fallback ve Pure AP!");
        staLostSince = 0;
        startPureAPMode();
      }
    }
  }
}

void checkBootButton() {
  static bool wasPressed = false;
  static bool longPressHandled = false;
  static bool progressShown = false;
  static bool debouncedPressed = false;
  static uint32_t lastRawChangeAt = 0;
  static bool lastRawPressed = false;
  static uint32_t pressStartAt = 0;
  static uint32_t lastBarDrawAt = 0;
  static uint8_t lastBarPct = 255;
  static bool waitingSecondClick = false;
  static uint32_t firstClickReleaseAt = 0;

  uint32_t now = millis();
  bool rawPressed = (digitalRead(BUTTON_BOOT_PIN) == LOW);
  if (rawPressed != lastRawPressed) {
    lastRawPressed = rawPressed;
    lastRawChangeAt = now;
  }
  if (now - lastRawChangeAt >= 20) {
    debouncedPressed = rawPressed;
  }
  bool isPressed = debouncedPressed;

  // Neu het cua so nhan dup ma chi nhan 1 lan:
  // chi hien popup pin khi KHONG mo menu/QR va KHONG dang hien popup pin (khoa single-click 5s!)
  if (waitingSecondClick && !isPressed && (now - firstClickReleaseAt > BOOT_DBLCLICK_MS)) {
    waitingSecondClick = false;
    if (!shouldIgnoreBootSingleClickCore(isBatteryOverlayVisible(), bootMenuState != MENU_NONE || qrMode != QR_NONE)) {
      showBatteryPopup5s();
    }
  }

  if (isPressed) {
    if (!wasPressed) {
      wasPressed = true;
      longPressHandled = false;
      progressShown = false;
      pressStartAt = now;
      lastBarDrawAt = 0;
      lastBarPct = 255;

      // Phat hien nhan lan 2 ngay trong cua so nhan dup -> Mo Menu ngay ca khi popup pin dang hien!
      if (waitingSecondClick && (now - firstClickReleaseAt <= BOOT_DBLCLICK_MS) &&
          bootMenuState == MENU_NONE && qrMode == QR_NONE) {
        waitingSecondClick = false;
        longPressHandled = true;
        forceClearBatteryOverlay();
        if (wifiEcoSleeping) {
          showStatus(tr("Bat lai Wi-Fi...", "Waking Wi-Fi..."), TFT_CYAN);
          wakeWifiFromEcoSleep();
        } else {
          touchNetworkActivity();
        }
        bootMenuState = MENU_QR_APP;
        bootMenuAt = millis();
        drawBootMenuScreen(-1);
        return;
      }
      waitingSecondClick = false;
    } else if (!longPressHandled) {
      uint32_t elapsed = now - pressStartAt;
      // Chi cho phep nhan giu trong Menu; 0..399ms = click, >=400ms moi bat dau chay thanh 0..100%
      if (bootMenuState != MENU_NONE) {
        bootMenuAt = now;
        bool isDanger = (bootMenuState == MENU_RESET_KEYS || bootMenuState == MENU_FACTORY_RESET);
        if (elapsed >= BOOT_HOLD_MS) {
          longPressHandled = true;
          drawBootHoldProgress(100, isDanger, !progressShown);
          smartDelayCheckSwitch(120);
          progressShown = false;
          if (bootMenuState == MENU_RESET_KEYS) {
            pairedKeysRaw = "";
            prefs.remove("paired_keys");
            resetAuthLockout();
            showStatus(tr("Da xoa Key!", "Keys cleared!"), TFT_YELLOW);
            smartDelayCheckSwitch(1000);
            closeQrAndRestore();
          } else if (bootMenuState == MENU_FACTORY_RESET) {
            stopAnimationPlayback();
            prefs.clear();
            showStatus(tr("Da reset! Reboot...", "Reset! Rebooting..."), TFT_RED);
            smartDelayCheckSwitch(1200);
            ESP.restart();
          } else if (bootMenuState == MENU_QR_WIFI) {
            drawWifiQrScreen(0);
          } else {
            resetAuthLockout();
            drawAppPairQrScreen();
          }
        } else if (isBootHoldConfirmedCore(elapsed, BOOT_HOLD_THRESHOLD_MS) && (now - lastBarDrawAt >= 33)) {
          uint8_t pct = calcBootHoldProgressCore(elapsed, BOOT_HOLD_THRESHOLD_MS, BOOT_HOLD_MS);
          if (!progressShown || pct != lastBarPct) {
            drawBootHoldProgress(pct, isDanger, !progressShown);
            progressShown = true;
            lastBarPct = pct;
            lastBarDrawAt = now;
          }
        }
      }
    }
  } else {
    if (wasPressed && !longPressHandled) {
      uint32_t heldMs = now - pressStartAt;
      if (bootMenuState != MENU_NONE) {
        bool isDanger = (bootMenuState == MENU_RESET_KEYS || bootMenuState == MENU_FACTORY_RESET);
        if (isBootHoldConfirmedCore(heldMs, BOOT_HOLD_THRESHOLD_MS)) {
          if (progressShown) {
            drawBootHoldProgress(0, isDanger, true);
          }
          bootMenuAt = now;
        } else {
          int prevSel = (int)bootMenuState - 1;
          if (bootMenuState == MENU_QR_APP) {
            bootMenuState = MENU_QR_WIFI;
            bootMenuAt = now;
            drawBootMenuScreen(prevSel);
          } else if (bootMenuState == MENU_QR_WIFI) {
            bootMenuState = MENU_RESET_KEYS;
            bootMenuAt = now;
            drawBootMenuScreen(prevSel);
          } else if (bootMenuState == MENU_RESET_KEYS) {
            bootMenuState = MENU_FACTORY_RESET;
            bootMenuAt = now;
            drawBootMenuScreen(prevSel);
          } else {
            closeQrAndRestore();
          }
        }
      } else if (qrMode == QR_WIFI) {
        if (heldMs < 800) {
          slideWifiQrToNextPage();
        }
      } else if (qrMode != QR_NONE) {
        if (heldMs < 800) {
          closeQrAndRestore();
        }
      } else {
        // Ghi nhan nhan ngan de nhan dup van mo duoc Menu ngay ca khi popup pin dang hien
        if (heldMs < 700) {
          waitingSecondClick = true;
          firstClickReleaseAt = now;
        }
      }
    }
    wasPressed = false;
    longPressHandled = false;
    progressShown = false;
    lastBarPct = 255;
  }

  if (bootMenuState != MENU_NONE && (millis() - bootMenuAt >= MENU_TIMEOUT_MS)) {
    closeQrAndRestore();
  }
}
