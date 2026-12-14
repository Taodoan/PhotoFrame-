#include "wifi_mgr.h"
#include "config.h"
#include "app_state.h"
#include "display_mgr.h"
#include <WiFi.h>
#include <ESPmDNS.h>
#include <esp_system.h>

static uint32_t staLostSince = 0;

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

  // Ưu tiên 1: Nếu đã cài Wi-Fi nhà -> Chạy THUẦN WIFI_STA (không bật AP để không lag)
  if (!staSsid.isEmpty()) {
    if (connectHomeWiFi(9000)) {
      return;
    }
  }

  // Dự phòng: Chưa cài Wi-Fi nhà hoặc không kết nối được -> Bật THUẦN WIFI_AP
  startPureAPMode();
}

bool connectHomeWiFi(uint32_t timeoutMs) {
  if (staSsid.isEmpty()) return false;

  Serial.printf("[WiFi] Dang ket noi Wi-Fi nha (Pure STA): %s ...\n", staSsid.c_str());
  showNetworkSplash("Connecting WiFi", staSsid.c_str(), TFT_YELLOW);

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
    delay(200);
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
    showNetworkSplash(staIP.toString().c_str(), subLine.c_str(), TFT_GREEN);
    delay(3500);
    return true;
  } else {
    Serial.println("[WiFi] Ket noi STA that bai! Chuyen sang Pure AP.");
    startPureAPMode();
    showNetworkSplash(apSsid.c_str(), WiFi.softAPIP().toString().c_str(), TFT_CYAN);
    delay(1500);
    return false;
  }
}

void checkWiFiWatchdog() {
  // Nếu đang ở chế độ STA mà rớt mạng Wi-Fi nhà quá 45 giây -> tự động bật lại AP dự phòng
  if (!apRunning && !staSsid.isEmpty()) {
    if (WiFi.status() == WL_CONNECTED) {
      staConnected = true;
      staLostSince = 0;
    } else {
      staConnected = false;
      if (staLostSince == 0) {
        staLostSince = millis();
      } else if (millis() - staLostSince >= 45000) {
        Serial.println("[WiFi] Mat mang nha >45s -> Fallback ve Pure AP!");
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
  static uint32_t pressStartAt = 0;
  static uint32_t lastBarDrawAt = 0;
  static uint8_t lastBarPct = 255;
  static bool waitingSecondClick = false;
  static uint32_t firstClickReleaseAt = 0;

  uint32_t now = millis();
  bool isPressed = (digitalRead(BUTTON_BOOT_PIN) == LOW);

  // Nếu đã hết thời gian chờ nhấn đúp mà người dùng chỉ nhấn nhả 1 lần ở màn hình chính -> hiện % pin 5 giây!
  if (waitingSecondClick && !isPressed && (now - firstClickReleaseAt > BOOT_DBLCLICK_MS)) {
    waitingSecondClick = false;
    if (bootMenuState == MENU_NONE && qrMode == QR_NONE) {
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

      // Phát hiện nhấn lần 2 ngay trong cửa sổ nhấn đúp từ màn hình chính -> Mở Menu chọn chế độ!
      if (waitingSecondClick && (now - firstClickReleaseAt <= BOOT_DBLCLICK_MS) &&
          bootMenuState == MENU_NONE && qrMode == QR_NONE) {
        waitingSecondClick = false;
        longPressHandled = true; // Chặn xử lý lặp khi nhả lần nhấn thứ 2
        batteryOverlayUntil = 0;
        bootMenuState = MENU_QR_APP;
        bootMenuAt = now;
        drawBootMenuScreen();
        return;
      }
      waitingSecondClick = false;
    } else if (!longPressHandled) {
      uint32_t elapsed = now - pressStartAt;
      // Chỉ cho phép nhấn giữ 3 giây khi ĐANG Ở TRONG MENU (bỏ nhấn giữ mở QR trực tiếp từ màn chính)
      if (bootMenuState != MENU_NONE) {
        bootMenuAt = now;
        if (elapsed >= BOOT_HOLD_MS) {
          longPressHandled = true;
          bool isDanger = (bootMenuState == MENU_RESET_KEYS);
          drawBootHoldProgress(100, isDanger, !progressShown);
          delay(120);
          progressShown = false;
          if (bootMenuState == MENU_RESET_KEYS) {
            pairedKeysRaw = "";
            prefs.remove("paired_keys");
            showStatus("Da xoa Key!", TFT_YELLOW);
            delay(1000);
            closeQrAndRestore();
          } else {
            drawAppPairQrScreen();
          }
        } else if (elapsed >= 200 && (now - lastBarDrawAt >= 40)) {
          uint8_t pct = (uint8_t)((elapsed * 100UL) / BOOT_HOLD_MS);
          if (pct != lastBarPct) {
            drawBootHoldProgress(pct, bootMenuState == MENU_RESET_KEYS, !progressShown);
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
        if (heldMs >= 600) {
          if (progressShown) {
            drawBootHoldProgress(0, bootMenuState == MENU_RESET_KEYS);
            bootMenuAt = now;
          }
        } else if (bootMenuState == MENU_QR_APP) {
          bootMenuState = MENU_RESET_KEYS;
          bootMenuAt = now;
          drawBootMenuScreen();
        } else {
          closeQrAndRestore();
        }
      } else if (qrMode != QR_NONE) {
        if (heldMs < 800) {
          closeQrAndRestore();
        }
      } else {
        // Đang ở màn hình ảnh chính: ghi nhận nhấn nhả ngắn, chờ xem có nhấn lần 2 (double-click) không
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
