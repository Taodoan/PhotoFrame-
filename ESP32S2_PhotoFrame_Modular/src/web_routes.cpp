#include "web_routes.h"
#include "config.h"
#include "app_state.h"
#include "display_mgr.h"
#include "storage_mgr.h"
#include "wifi_mgr.h"
#include "power_mgr.h"
#include "logic_core.h"
#include "web_ui.h"
#include <WiFi.h>
#include <ESPmDNS.h>
#include <LittleFS.h>
#include <Update.h>

static bool uploadOk = false;
static bool uploadHasError = false;
static String uploadMessage = "No upload";
static File uploadTempFile;
static size_t uploadWrittenBytes = 0;
static uint8_t uploadFirstFourBytes[4] = {0, 0, 0, 0};
static uint8_t uploadLastTwoBytes[2] = {0, 0};

static bool otaOk = false;
static bool otaHasError = false;
static String otaMessage = "No firmware received";
static size_t otaTotalExpected = 0;
static size_t otaWrittenBytes = 0;
static uint8_t otaLastPctShown = 255;

static bool hasPairedKeys() {
  return pairedKeysRaw.length() > 0;
}

static bool isKeyValid(const String &key) {
  return isKeyInNewlineListCore(pairedKeysRaw.c_str(), key.c_str());
}

static bool isAuthorizedReadOnly(bool isOtaEndpoint) {
  bool hasKeys = hasPairedKeys();
  String k = server.hasHeader("X-Frame-Key") ? server.header("X-Frame-Key") : server.arg("key");
  k.trim();
  bool keyOk = hasKeys && isKeyValid(k);
  bool directAp = (apRunning && WiFi.status() != WL_CONNECTED);
  return isRequestAuthorizedCore(hasKeys, keyOk, directAp, isOtaEndpoint);
}

static bool checkRequestAuthorized(bool isOtaEndpoint, String *outErrMsg = nullptr, int *outHttpCode = nullptr) {
  touchNetworkActivity();
  uint32_t now = millis();
  if (isAuthLockedNowCore(now, authLockedUntil)) {
    uint32_t remainSec = ((authLockedUntil - now) + 999UL) / 1000UL;
    if (outHttpCode) *outHttpCode = 429;
    if (outErrMsg) {
      *outErrMsg = "Tam khoa bao mat (qua nhieu yeu cau sai). Thu lai sau " +
                   String((unsigned long)remainSec) + "s!";
    }
    return false;
  }

  bool hasKeys = hasPairedKeys();
  String k = server.hasHeader("X-Frame-Key") ? server.header("X-Frame-Key") : server.arg("key");
  k.trim();
  bool keyOk = hasKeys && isKeyValid(k);
  bool directAp = (apRunning && WiFi.status() != WL_CONNECTED);
  bool ok = isRequestAuthorizedCore(hasKeys, keyOk, directAp, isOtaEndpoint);
  if (ok) {
    authFailCount = 0;
    authFailWindowStart = 0;
    if (outHttpCode) *outHttpCode = 200;
    return true;
  }

  if (hasKeys || isOtaEndpoint) {
    if (authFailWindowStart == 0 || (now - authFailWindowStart > AUTH_FAIL_WINDOW_MS)) {
      authFailWindowStart = now;
      authFailCount = 1;
    } else if (authFailCount < 255) {
      ++authFailCount;
    }
    if (authFailCount >= AUTH_MAX_FAILS) {
      authLockedUntil = now + AUTH_LOCKOUT_MS;
      authFailCount = 0;
      authFailWindowStart = 0;
      if (outHttpCode) *outHttpCode = 429;
      if (outErrMsg) {
        *outErrMsg = "Tam khoa bao mat 120s do thu sai Key qua nhieu lan!";
      }
      return false;
    }
  }

  if (outHttpCode) *outHttpCode = 401;
  if (outErrMsg != nullptr) {
    *outErrMsg = (isOtaEndpoint && !hasKeys)
                     ? "Unauthorized: Bắt buộc ghép đôi PIN/QR trước khi nạp Firmware OTA!"
                     : "Unauthorized: Pair via QR first";
  }
  return false;
}

static bool isAuthorizedRequest() {
  String errMsg;
  int httpCode = 401;
  if (checkRequestAuthorized(false, &errMsg, &httpCode)) return true;
  server.send(httpCode, "text/plain; charset=utf-8", errMsg);
  return false;
}

static void handleRoot() {
  touchNetworkActivity();
  Serial.printf("[HTTP] / from %s, heap=%u\n",
                server.client().remoteIP().toString().c_str(), ESP.getFreeHeap());
  const size_t total = index_html_gz_len;
  server.sendHeader("Content-Encoding", "gzip");
  server.sendHeader("Cache-Control", "no-store");
  server.sendHeader("Connection", "close");
  server.setContentLength(total);
  server.send(200, "text/html; charset=utf-8", "");
  const char *ptr = reinterpret_cast<const char *>(index_html_gz);
  size_t left = total;
  while (left > 0) {
    size_t n = left > 1024 ? 1024 : left;
    server.sendContent_P(ptr, n);
    ptr += n;
    left -= n;
    delay(1);
  }
  Serial.println("[HTTP] / (gzip) sent");
}

static void handleCaptivePortal() {
  server.sendHeader("Cache-Control", "no-store");
  server.sendHeader("Connection", "close");
  if (server.uri() == "/favicon.ico") {
    server.send(204, "text/plain", "");
    return;
  }
  server.send(404, "text/plain", "Not found");
}

#if PORTAL_FAKE_INTERNET
static void sendProbe204() {
  server.sendHeader("Cache-Control", "no-store");
  server.sendHeader("Connection", "close");
  server.send(204, "text/plain", "");
}

static void sendProbeText(const char *contentType, const char *body) {
  server.sendHeader("Cache-Control", "no-store");
  server.sendHeader("Connection", "close");
  server.send(200, contentType, body);
}
#endif

static void handleGallery() {
  if (!isAuthorizedRequest()) return;
  std::vector<PhotoMeta> photos = listPhotosWithSize();
  size_t totalBytes = LittleFS.totalBytes();
  size_t usedBytes = LittleFS.usedBytes();
  staConnected = (WiFi.status() == WL_CONNECTED && !apRunning);
  String staIpStr = staConnected ? WiFi.localIP().toString() : "";
  uint8_t hh = 0, mm = 0;
  bool ntpSynced = getSyncedTimeHm(hh, mm);
  char timeBuf[8] = "";
  if (ntpSynced) {
    snprintf(timeBuf, sizeof(timeBuf), "%02u:%02u", (unsigned)hh, (unsigned)mm);
  }

  BatteryStatus bat = getCachedBatteryStatus(false);
  bool pwrLow = isPowerSwitchPinLow();

  String json;
  json.reserve(512 + photos.size() * 96);
  json += "{";
  json += "\"total\":" + String(totalBytes) + ",";
  json += "\"used\":" + String(usedBytes) + ",";
  json += "\"brightness\":" + String(currentBrightness) + ",";
  json += "\"slideshow\":" + String(slideshowEnabled ? "true" : "false") + ",";
  json += "\"slideSec\":" + String(slideshowSec) + ",";
  json += "\"slideRandom\":" + String(slideshowRandom ? "true" : "false") + ",";
  json += "\"activeAlbumId\":\"" + jsonEscape(activeAlbumId) + "\",";
  json += "\"lang\":\"" + String(uiLangEn ? "en" : "vi") + "\",";
  json += "\"fwVersion\":\"" + String(FW_VERSION) + "\",";
  json += "\"rotation\":" + String((int)(displayRotation % 4) * 90) + ",";
  json += "\"nightMode\":" + String(nightModeEnabled ? "true" : "false") + ",";
  json += "\"nightStartMin\":" + String(nightStartMin) + ",";
  json += "\"nightEndMin\":" + String(nightEndMin) + ",";
  json += "\"nightBright\":" + String(nightBrightPct) + ",";
  json += "\"nightActive\":" + String(isNightDimActive ? "true" : "false") + ",";
  json += "\"clockOverlay\":" + String(clockOverlayEnabled ? "true" : "false") + ",";
  json += "\"ntpSynced\":" + String(ntpSynced ? "true" : "false") + ",";
  json += "\"timeStr\":\"" + String(timeBuf) + "\",";
  json += "\"batConnected\":" + String(bat.connected ? "true" : "false") + ",";
  json += "\"batMv\":" + String(bat.milliVolts) + ",";
  json += "\"batPinMv\":" + String(bat.rawPinMv) + ",";
  json += "\"batRatio\":" + String(batDividerRatio, 4) + ",";
  json += "\"batPct\":" + String(bat.percent) + ",";
  json += "\"pwrSwitch\":" + String(powerSwitchArmed ? "true" : "false") + ",";
  json += "\"pwrPinLow\":" + String(pwrLow ? "true" : "false") + ",";
  json += "\"ecoMode\":" + String(ecoModeEnabled ? "true" : "false") + ",";
  json += "\"ecoMin\":" + String(ecoIdleMin) + ",";
  json += "\"staConnected\":" + String(staConnected ? "true" : "false") + ",";
  json += "\"apSsid\":\"" + jsonEscape(apSsid) + "\",";
  json += "\"staSsid\":\"" + jsonEscape(staSsid) + "\",";
  json += "\"staIp\":\"" + staIpStr + "\",";
  json += "\"items\":[";
  for (size_t i = 0; i < photos.size(); ++i) {
    if (i > 0) json += ",";
    const String &p = photos[i].name;
    bool isAnim = p.endsWith(".pfa");
    json += "{\"name\":\"" + p + "\",\"url\":\"/photo?name=" + p + "\",\"size\":" + String(photos[i].size) + ",\"active\":" + String(p == activeFile ? "true" : "false") + ",\"anim\":" + String(isAnim ? "true" : "false") + "}";
  }
  json += "]}";

  server.sendHeader("Cache-Control", "no-store");
  server.send(200, "application/json", json);
}

static void handlePhoto() {
  if (!isAuthorizedRequest()) return;
  String name = server.arg("name");
  if (!isPhotoFile(name) || !LittleFS.exists(name)) {
    server.send(404, "text/plain", "File not found");
    return;
  }
  File f = LittleFS.open(name, "r");
  if (!f) {
    server.send(404, "text/plain", "Open error");
    return;
  }

  server.sendHeader("Cache-Control", "public, max-age=86400, immutable");
  server.sendHeader("Connection", "close");
  server.client().setNoDelay(true);

  if (name.endsWith(".pfa")) {
    // Trích xuất frame 0 của file ảnh động .pfa để làm thumbnail JPEG cho App & Web
    uint8_t hdr[14];
    uint8_t fCount = 0;
    uint16_t defDelay = 100;
    uint32_t frame0Size = 0;
    uint16_t dMs = 100;
    if (f.read(hdr, 14) != 14 ||
        !validatePfaHeaderCore(hdr, f.size(), fCount, defDelay) ||
        !validatePfaFrameHeaderCore(hdr + 8, 8, f.size(), defDelay, frame0Size, dMs)) {
      f.close();
      server.send(400, "text/plain", "Invalid PFA");
      return;
    }
    server.setContentLength(frame0Size);
    server.send(200, "image/jpeg", "");
    uint8_t *heapBuf = (uint8_t *)malloc(4096);
    uint8_t stackBuf[1024];
    uint8_t *buf = heapBuf ? heapBuf : stackBuf;
    size_t bufCap = heapBuf ? 4096 : sizeof(stackBuf);
    uint32_t left = frame0Size;
    while (left > 0) {
      size_t toRead = left > bufCap ? bufCap : left;
      size_t n = f.read(buf, toRead);
      if (n == 0) break;
      server.client().write(buf, n);
      left -= (uint32_t)n;
    }
    if (heapBuf) free(heapBuf);
    f.close();
    return;
  }

  if (name.endsWith(".jpg") || name.endsWith(".jpeg")) {
    server.streamFile(f, "image/jpeg");
  } else {
    server.streamFile(f, "image/bmp");
  }
  f.close();
}

static void handleSelect() {
  if (!isAuthorizedRequest()) return;
  String name = server.arg("name");
  if (!isPhotoFile(name) || !LittleFS.exists(name)) {
    server.send(404, "text/plain", "Not found");
    return;
  }
  activeFile = name;
  pendingDisplayFile = name;
  triggerDisplayNow = true;
  lastSlideshowAt = millis();
  prefs.putString("active", activeFile);
  server.send(200, "text/plain", "Selected");
}

static void handleDelete() {
  if (!isAuthorizedRequest()) return;
  String name = server.hasArg("name") ? server.arg("name") : activeFile;
  if (!isPhotoFile(name) || !LittleFS.exists(name)) {
    server.send(404, "text/plain", "Not found");
    return;
  }
  removeMediaAndNote(name);
  prunePhotoFromAlbums(name);
  std::vector<String> photos = listPhotos();
  if (photos.size() < 2) {
    slideshowEnabled = false;
    prefs.putBool("slide", false);
  }

  if (activeFile == name) {
    activeFile = photos.empty() ? String("") : photos.front();
    prefs.putString("active", activeFile);
    if (!activeFile.isEmpty()) {
      pendingDisplayFile = activeFile;
      triggerDisplayNow = true;
      lastSlideshowAt = millis();
    } else {
      showStatus(tr("Khong co anh", "No photos"), TFT_YELLOW);
    }
  }
  server.send(200, "text/plain", "Deleted");
}

static void handleBrightness() {
  if (!isAuthorizedRequest()) return;
  if (server.hasArg("val")) {
    int val = server.arg("val").toInt();
    currentBrightness = (uint8_t)constrain(val, 0, 100);
#if TFT_BL_PIN >= 0
    refreshBacklightNow();
#endif
    if (server.arg("save") == "1") {
      prefs.putUChar("bright", currentBrightness);
    }
  }
  server.send(200, "text/plain", String(currentBrightness));
}

static void handleSettingsSave() {
  if (!isAuthorizedRequest()) return;

  bool needRedraw = false;
  if (server.hasArg("rot")) {
    int r = server.arg("rot").toInt();
    uint8_t rotIdx = (r >= 90) ? (uint8_t)((r / 90) % 4) : (uint8_t)(constrain(r, 0, 3));
    if (rotIdx != displayRotation) {
      displayRotation = rotIdx;
      prefs.putUChar("rot", displayRotation);
      applyDisplayRotation(displayRotation, false);
      needRedraw = true;
    }
  }
  if (server.hasArg("night")) {
    nightModeEnabled = (server.arg("night") == "1");
    prefs.putBool("night_en", nightModeEnabled);
  }
  if (server.hasArg("nightStartMin")) {
    nightStartMin = (uint16_t)constrain(server.arg("nightStartMin").toInt(), 0, 1439);
    prefs.putUShort("night_sm", nightStartMin);
  }
  if (server.hasArg("nightEndMin")) {
    nightEndMin = (uint16_t)constrain(server.arg("nightEndMin").toInt(), 0, 1439);
    prefs.putUShort("night_em", nightEndMin);
  }
  if (server.hasArg("nightBright")) {
    nightBrightPct = (uint8_t)constrain(server.arg("nightBright").toInt(), 0, 30);
    prefs.putUChar("night_br", nightBrightPct);
  }
  if (server.hasArg("clock")) {
    bool wantClock = (server.arg("clock") == "1");
    if (wantClock != clockOverlayEnabled) {
      clockOverlayEnabled = wantClock;
      prefs.putBool("clk_ovl", clockOverlayEnabled);
      if (clockOverlayEnabled) {
        if (!isAnimationPlaying()) drawCornerClockBadge();
      } else {
        needRedraw = true;
      }
    }
  }

  if (server.hasArg("pwrSwitch")) {
    bool wantSw = (server.arg("pwrSwitch") == "1");
    powerSwitchArmed = wantSw;
    prefs.putBool("pwr_sw", powerSwitchArmed);
    if (powerSwitchArmed) {
      // Đợi trả HTTP 200 xong rồi mới kiểm tra ngủ sâu nếu chân GPIO 3 đang hở
      powerSwitchGraceUntil = millis() + 900UL;
    }
  }
  if (server.hasArg("ecoMode")) {
    ecoModeEnabled = (server.arg("ecoMode") == "1");
    prefs.putBool("eco_en", ecoModeEnabled);
    touchNetworkActivity();
  }
  if (server.hasArg("ecoMin")) {
    ecoIdleMin = (uint16_t)constrain(server.arg("ecoMin").toInt(), 1, 60);
    prefs.putUShort("eco_min", ecoIdleMin);
    touchNetworkActivity();
  }
  if (server.hasArg("batCalMv")) {
    long calMv = server.arg("batCalMv").toInt();
    if (calMv != 0 && (calMv < 3000 || calMv > 4500)) {
      server.send(400, "text/plain; charset=utf-8",
                  "Điện áp hiệu chuẩn phải nằm trong khoảng 3.00V - 4.50V (hoặc 0 để về mặc định)!");
      return;
    }
    if (!calibrateBatteryFromActualMv((uint16_t)calMv)) {
      server.send(400, "text/plain; charset=utf-8",
                  "Chưa phát hiện cầu phân áp pin (GPIO 1) hoặc tỷ lệ phân áp không hợp lệ!");
      return;
    }
  }

  if (server.hasArg("lang")) {
    String l = server.arg("lang");
    l.trim();
    l.toLowerCase();
    if (l == "vi" || l == "en") {
      bool wantEn = (l == "en");
      if (wantEn != uiLangEn) {
        uiLangEn = wantEn;
        prefs.putString("lang", uiLangEn ? "en" : "vi");
        if (bootMenuState != MENU_NONE) {
          drawBootMenuScreen(-1);
        } else if (qrMode == QR_NONE && activeFile.isEmpty()) {
          needRedraw = true;
        }
      }
    }
  }

  evaluateNightModeNow();
  if (!isBatteryOverlayVisible() && bootMenuState == MENU_NONE && qrMode == QR_NONE) {
    smoothBacklightTo(getEffectiveBrightness(), 140);
  } else {
    refreshBacklightNow();
  }

  if (needRedraw && bootMenuState == MENU_NONE && qrMode == QR_NONE) {
    pendingDisplayFile = activeFile;
    if (!activeFile.isEmpty()) {
      triggerDisplayNow = true;
    } else {
      showStatus(tr("San sang", "Frame Ready"), TFT_GREEN);
    }
  }

  server.sendHeader("Cache-Control", "no-store");
  server.send(200, "application/json", "{\"status\":\"ok\"}");
}

static void handleAlbumsGet() {
  if (!isAuthorizedRequest()) return;
  std::vector<AlbumEntry> albums;
  String storedActive;
  loadAlbums(albums, storedActive);
  String canon = serializeAlbumsJson(activeAlbumId, albums);
  server.sendHeader("Cache-Control", "no-store");
  server.send(200, "application/json", canon);
}

static void handleAlbumsSave() {
  if (!isAuthorizedRequest()) return;
  String raw = server.hasArg("data") ? server.arg("data") : server.arg("plain");
  if (raw.isEmpty() && server.hasArg("plain")) raw = server.arg("plain");
  if (raw.isEmpty() || raw.length() > MAX_ALBUMS_JSON) {
    server.send(400, "text/plain; charset=utf-8", "Invalid albums payload size");
    return;
  }

  std::vector<AlbumEntry> albums;
  bool hasAct = false;
  String parsedActive;
  if (!parseAlbumsJson(raw, albums, hasAct, parsedActive)) {
    server.send(400, "text/plain; charset=utf-8", "Malformed albums JSON");
    return;
  }

  String candidateActive = hasAct ? parsedActive : activeAlbumId;
  bool actValid = false;
  for (size_t i = 0; i < albums.size(); ++i) {
    if (albums[i].id == candidateActive) {
      actValid = true;
      break;
    }
  }
  String nextActive = actValid ? candidateActive : String("");
  String canon = serializeAlbumsJson(nextActive, albums);
  if (!writeAlbumsAtomic(canon)) {
    server.send(500, "text/plain; charset=utf-8", "Failed to save albums");
    return;
  }
  if (nextActive != activeAlbumId) {
    activeAlbumId = nextActive;
    prefs.putString("slide_alb", activeAlbumId);
  }
  server.sendHeader("Cache-Control", "no-store");
  server.send(200, "application/json", canon);
}

static void handleSlideshow() {
  if (!isAuthorizedRequest()) return;
  if (server.hasArg("album")) {
    String alb = server.arg("album");
    alb.trim();
    if (alb.isEmpty()) {
      activeAlbumId = "";
      prefs.putString("slide_alb", "");
    } else {
      bool found = false;
      std::vector<String> albPhotos = getAlbumPhotosById(alb, &found);
      if (!found) {
        server.send(404, "text/plain; charset=utf-8", "Album not found");
        return;
      }
      activeAlbumId = alb;
      prefs.putString("slide_alb", activeAlbumId);
      if (server.arg("state") == "1" && albPhotos.size() < 2) {
        slideshowEnabled = false;
        prefs.putBool("slide", false);
        server.send(400, "text/plain; charset=utf-8", "Can it nhat 2 anh trong bo suu tap");
        return;
      }
    }
  }
  if (server.hasArg("sec")) {
    uint16_t s = (uint16_t)constrain(server.arg("sec").toInt(), 3, 600);
    if (s != slideshowSec) {
      slideshowSec = s;
      slideshowIntervalMs = (uint32_t)slideshowSec * 1000UL;
      prefs.putUShort("slide_sec", slideshowSec);
    }
  }
  if (server.hasArg("random")) {
    bool rnd = (server.arg("random") == "1");
    if (rnd != slideshowRandom) {
      slideshowRandom = rnd;
      prefs.putBool("slide_rnd", slideshowRandom);
    }
  }
  if (server.hasArg("state")) {
    bool want = (server.arg("state") == "1");
    if (want) {
      std::vector<String> pool = getSlideshowPhotoPool();
      if (pool.size() < 2) {
        slideshowEnabled = false;
        prefs.putBool("slide", false);
        server.send(400, "text/plain; charset=utf-8", "Can it nhat 2 anh de trinh chieu");
        return;
      }
      if (!activeAlbumId.isEmpty()) {
        bool curInPool = false;
        for (size_t i = 0; i < pool.size(); ++i) {
          if (pool[i] == activeFile) { curInPool = true; break; }
        }
        if (!curInPool) {
          activeFile = slideshowRandom ? pool[esp_random() % pool.size()] : pool[0];
          pendingDisplayFile = activeFile;
          triggerDisplayNow = true;
          prefs.putString("active", activeFile);
        }
      }
    }
    slideshowEnabled = want;
    prefs.putBool("slide", slideshowEnabled);
  }
  lastSlideshowAt = millis();
  server.send(200, "text/plain", slideshowEnabled ? "Slideshow on" : "Slideshow off");
}

static void handleWifiScan() {
  if (!isAuthorizedRequest()) return;
  bool wasPureAp = apRunning;
  int n = WiFi.scanNetworks(false, false);
  String json = "[";
  for (int i = 0; i < n; ++i) {
    if (i > 0) json += ",";
    json += "{\"ssid\":\"" + jsonEscape(WiFi.SSID(i)) + "\",\"rssi\":" + String(WiFi.RSSI(i)) + "}";
  }
  json += "]";
  WiFi.scanDelete();
  if (wasPureAp) {
    WiFi.mode(WIFI_AP); // Giữ Pure AP không bật ngầm STA
  }
  server.sendHeader("Cache-Control", "no-store");
  server.send(200, "application/json", json);
}

static void handleWifiSave() {
  if (!isAuthorizedRequest()) return;
  if (!server.hasArg("ssid") || server.arg("ssid").isEmpty()) {
    server.send(400, "text/plain", "Missing SSID");
    return;
  }
  staSsid = server.arg("ssid");
  staPass = server.arg("pass");
  prefs.putString("sta_ssid", staSsid);
  prefs.putString("sta_pass", staPass);

  pendingWifiConnect = true;
  server.send(200, "text/plain", "Connecting");
}

static void handleWifiClear() {
  if (!isAuthorizedRequest()) return;
  staSsid = "";
  staPass = "";
  staConnected = false;
  prefs.remove("sta_ssid");
  prefs.remove("sta_pass");
  server.send(200, "text/plain", "Cleared");
  delay(50);
  startPureAPMode();
}

static void handleQr() {
  if (!isAuthorizedRequest()) return;
  String mode = server.arg("mode");
  if (mode == "off") {
    pendingQrMode = -1;
    triggerQrClose = true;
  } else if (mode == "wifi") {
    pendingQrMode = QR_WIFI;
  } else {
    pendingQrMode = QR_APP_PAIR;
  }
  server.send(200, "text/plain", "OK");
}

static void handleInfo() {
  touchNetworkActivity();
  staConnected = (WiFi.status() == WL_CONNECTED && !apRunning);
  String staIpStr = staConnected ? WiFi.localIP().toString() : "";
  String json = "{";
  json += "\"name\":\"ESP32-S2 PhotoFrame\",";
  json += "\"apSsid\":\"" + jsonEscape(apSsid) + "\",";
  json += "\"staConnected\":" + String(staConnected ? "true" : "false") + ",";
  json += "\"staSsid\":\"" + jsonEscape(staSsid) + "\",";
  json += "\"staIp\":\"" + staIpStr + "\",";
  json += "\"lang\":\"" + String(uiLangEn ? "en" : "vi") + "\",";
  json += "\"fwVersion\":\"" + String(FW_VERSION) + "\",";
  json += "\"authRequired\":" + String(!isAuthorizedReadOnly(false) ? "true" : "false") + ",";
  json += "\"paired\":" + String(hasPairedKeys() ? "true" : "false");
  json += "}";
  server.sendHeader("Cache-Control", "no-store");
  server.send(200, "application/json", json);
}

static void handlePair() {
  touchNetworkActivity();
  if (qrMode != QR_APP_PAIR || currentPairPin.isEmpty()) {
    server.send(403, "text/plain; charset=utf-8", "Hãy nhấn đúp (2 lần) nút BOOT trên khung để vào Menu -> giữ 3s mở QR ghép đôi!");
    return;
  }
  String pin = server.arg("pin");
  String key = server.arg("deviceKey");
  pin.trim();
  key.trim();

  if (key.length() < 8 || key.length() > 64) {
    server.send(400, "text/plain; charset=utf-8", "Key thiết bị không hợp lệ");
    return;
  }

  if (pin != currentPairPin) {
    ++pairPinFailCount;
    if (pairPinFailCount >= MAX_PIN_ATTEMPTS) {
      currentPairPin = "";
      pairPinFailCount = 0;
      triggerQrClose = true;
      server.send(403, "text/plain; charset=utf-8",
                  "Nhập sai PIN quá 5 lần! Đã hủy mã QR, hãy nhấn đúp nút BOOT trên khung để mở lại QR mới.");
      return;
    }
    uint8_t remain = MAX_PIN_ATTEMPTS - pairPinFailCount;
    server.send(403, "text/plain; charset=utf-8",
                "Mã PIN không đúng (còn " + String(remain) + " lần thử)");
    return;
  }

  pairPinFailCount = 0;

  if (!isKeyValid(key)) {
    std::vector<String> keys;
    int start = 0;
    while (start < (int)pairedKeysRaw.length()) {
      int nl = pairedKeysRaw.indexOf('\n', start);
      String line = (nl < 0) ? pairedKeysRaw.substring(start) : pairedKeysRaw.substring(start, nl);
      line.trim();
      if (!line.isEmpty()) keys.push_back(line);
      if (nl < 0) break;
      start = nl + 1;
    }
    while (keys.size() >= MAX_PAIRED_DEVICES) {
      keys.erase(keys.begin());
    }
    keys.push_back(key);

    pairedKeysRaw = "";
    for (size_t i = 0; i < keys.size(); ++i) {
      if (i > 0) pairedKeysRaw += "\n";
      pairedKeysRaw += keys[i];
    }
    prefs.putString("paired_keys", pairedKeysRaw);
  }

  // Trả HTTP 200 NGAY LẬP TỨC (không delay chặn socket), sau đó mới cập nhật màn hình trong loop()
  server.sendHeader("Connection", "close");
  server.send(200, "application/json", "{\"status\":\"paired\"}");
  triggerPairSuccess = true;
}

static void handleRemoteGet() {
  if (!isAuthorizedRequest()) return;
  String mask = "";
  if (tgBotToken.length() > 10) {
    mask = tgBotToken.substring(0, 6) + "..." + tgBotToken.substring(tgBotToken.length() - 4);
  }
  String json = "{";
  json += "\"enabled\":" + String(remoteEnabled ? "true" : "false") + ",";
  json += "\"hasToken\":" + String(tgBotToken.length() > 15 ? "true" : "false") + ",";
  json += "\"tokenMask\":\"" + jsonEscape(mask) + "\",";
  json += "\"chatId\":\"" + jsonEscape(tgChatId) + "\",";
  json += "\"status\":\"" + jsonEscape(remoteLastStatus) + "\"";
  json += "}";
  server.sendHeader("Cache-Control", "no-store");
  server.send(200, "application/json", json);
}

static bool hasValidChatIdString(const String &s) {
  for (size_t i = 0; i < s.length(); ++i) {
    if (s[i] >= '0' && s[i] <= '9') return true;
  }
  return false;
}

static void handleRemoteSave() {
  if (!isAuthorizedRequest()) return;
  if (server.arg("clear") == "1") {
    remoteEnabled = false;
    tgBotToken = "";
    tgChatId = "";
    tgUpdateOffset = 0;
    prefs.remove("tg_enable");
    prefs.remove("tg_token");
    prefs.remove("tg_chat");
    prefs.remove("tg_offset");
    remoteLastStatus = "Da xoa cau hinh tu xa";
    server.send(200, "text/plain", "Saved");
    return;
  }

  if (server.hasArg("token")) {
    String tok = server.arg("token");
    tok.trim();
    if (!tok.isEmpty()) {
      tgBotToken = tok;
      prefs.putString("tg_token", tgBotToken);
    }
  }
  if (server.hasArg("chatId")) {
    String cid = server.arg("chatId");
    cid.trim();
    tgChatId = cid;
    prefs.putString("tg_chat", tgChatId);
  }
  if (server.hasArg("enabled")) {
    bool wantEnable = (server.arg("enabled") == "1");
    if (wantEnable && !hasValidChatIdString(tgChatId)) {
      remoteEnabled = false;
      prefs.putBool("tg_enable", false);
      remoteLastStatus = "Chua nhap Chat ID duoc phep gui!";
      server.send(400, "text/plain; charset=utf-8",
                  "Bắt buộc nhập ít nhất 1 Chat ID để bật tự động nhận ảnh từ xa!");
      return;
    }
    remoteEnabled = wantEnable;
    prefs.putBool("tg_enable", remoteEnabled);
  }
  if (remoteEnabled && tgBotToken.length() > 15 && hasValidChatIdString(tgChatId)) {
    triggerRemotePollNow = true;
  }
  server.send(200, "text/plain", "Saved");
}

static void handleRemoteCheck() {
  if (!isAuthorizedRequest()) return;
  triggerRemotePollNow = true;
  server.send(200, "text/plain", "Checking");
}

static void handleUpload() {
  HTTPUpload &upload = server.upload();

  if (upload.status == UPLOAD_FILE_START) {
    uploadOk = false;
    uploadHasError = false;
    uploadMessage = "Upload failed";
    uploadWrittenBytes = 0;
    uploadFirstFourBytes[0] = uploadFirstFourBytes[1] = uploadFirstFourBytes[2] = uploadFirstFourBytes[3] = 0;
    uploadLastTwoBytes[0] = uploadLastTwoBytes[1] = 0;

    if (!checkRequestAuthorized(false, &uploadMessage)) {
      uploadHasError = true;
      return;
    }

    if (isRemoteBusy) {
      uploadHasError = true;
      uploadMessage = "Khung đang đồng bộ ảnh từ xa, vui lòng thử lại sau vài giây!";
      return;
    }

    if (uploadTempFile) uploadTempFile.close();
    LittleFS.remove("/upload.tmp");

    long contentLen = server.hasHeader("Content-Length")
                          ? server.header("Content-Length").toInt()
                          : 0;
    if (contentLen > (long)(MAX_UPLOAD_SIZE + 4096)) {
      uploadHasError = true;
      uploadMessage = "File ảnh vượt quá 300 KB!";
      return;
    }

    size_t expectedBytes = (contentLen > 256)
                               ? (size_t)(contentLen - 128)
                               : (64 * 1024);
    size_t requiredFree = expectedBytes + FS_SAFETY_MARGIN;
    size_t freeNow = getFreeStorageBytes();
    if (freeNow < requiredFree) {
      uploadHasError = true;
      uploadMessage = "Bộ nhớ Flash không đủ (cần ~" +
                      String((requiredFree + 1023) / 1024) +
                      " KB, còn trống " + String(freeNow / 1024) +
                      " KB). Vui lòng xóa bớt ảnh cũ!";
      return;
    }

    uploadTempFile = LittleFS.open("/upload.tmp", "w");
    if (!uploadTempFile) {
      uploadHasError = true;
      uploadMessage = "Lỗi tạo file tạm trên LittleFS";
    }
  } else if (upload.status == UPLOAD_FILE_WRITE) {
    if (!uploadHasError && uploadTempFile && upload.currentSize > 0) {
      if (uploadWrittenBytes + upload.currentSize > MAX_UPLOAD_SIZE) {
        uploadHasError = true;
        uploadMessage = "File ảnh vượt quá 300 KB!";
        uploadTempFile.close();
        LittleFS.remove("/upload.tmp");
      } else if (getFreeStorageBytes() < upload.currentSize + 8192) {
        uploadHasError = true;
        uploadMessage = "Bộ nhớ Flash đã đầy! Vui lòng xóa bớt ảnh cũ.";
        uploadTempFile.close();
        LittleFS.remove("/upload.tmp");
      } else {
        if (uploadWrittenBytes < 4) {
          for (size_t i = 0; i < upload.currentSize && (uploadWrittenBytes + i) < 4; ++i) {
            uploadFirstFourBytes[uploadWrittenBytes + i] = upload.buf[i];
          }
        }
        if (upload.currentSize >= 2) {
          uploadLastTwoBytes[0] = upload.buf[upload.currentSize - 2];
          uploadLastTwoBytes[1] = upload.buf[upload.currentSize - 1];
        } else if (upload.currentSize == 1) {
          uploadLastTwoBytes[0] = uploadLastTwoBytes[1];
          uploadLastTwoBytes[1] = upload.buf[0];
        }

        size_t written = uploadTempFile.write(upload.buf, upload.currentSize);
        if (written != upload.currentSize) {
          uploadHasError = true;
          uploadMessage = "Lỗi ghi Flash LittleFS";
          uploadTempFile.close();
          LittleFS.remove("/upload.tmp");
        } else {
          uploadWrittenBytes += written;
        }
      }
    }
  } else if (upload.status == UPLOAD_FILE_END) {
    if (uploadTempFile) uploadTempFile.close();

    if (!uploadHasError) {
      bool validJpeg = (uploadWrittenBytes >= 100) &&
                       (uploadFirstFourBytes[0] == 0xFF && uploadFirstFourBytes[1] == 0xD8 && uploadFirstFourBytes[2] == 0xFF) &&
                       (uploadLastTwoBytes[0] == 0xFF && uploadLastTwoBytes[1] == 0xD9);
      bool isPfaMagic = (uploadWrittenBytes >= 20) &&
                        (uploadFirstFourBytes[0] == 'P' && uploadFirstFourBytes[1] == 'F' &&
                         uploadFirstFourBytes[2] == 'A' && uploadFirstFourBytes[3] == '1');

      if (isPfaMagic && LittleFS.exists("/upload.tmp") && validatePfaFile("/upload.tmp")) {
        String dest = nextMediaFilename(".pfa");
        if (dest.length() > 0 && LittleFS.rename("/upload.tmp", dest)) {
          activeFile = dest;
          pendingDisplayFile = dest;
          triggerDisplayNow = true;
          lastSlideshowAt = millis();
          prefs.putString("active", activeFile);
          uploadOk = true;
          uploadMessage = "Đã lưu ảnh động thành công: " + dest.substring(1);
        } else {
          uploadMessage = "Lỗi lưu file ảnh động";
        }
      } else if (validJpeg && LittleFS.exists("/upload.tmp")) {
        String dest = nextMediaFilename(".jpg");
        if (dest.length() > 0 && LittleFS.rename("/upload.tmp", dest)) {
          activeFile = dest;
          pendingDisplayFile = dest;
          triggerDisplayNow = true;
          lastSlideshowAt = millis();
          prefs.putString("active", activeFile);
          uploadOk = true;
          uploadMessage = "Đã lưu ảnh thành công: " + dest.substring(1);
        } else {
          uploadMessage = "Lỗi lưu file vào danh mục";
        }
      } else {
        uploadMessage = "Dữ liệu không hợp lệ (Cần JPEG hoặc ảnh động PFA)";
      }
    }
    if (LittleFS.exists("/upload.tmp")) LittleFS.remove("/upload.tmp");
  } else if (upload.status == UPLOAD_FILE_ABORTED) {
    if (uploadTempFile) uploadTempFile.close();
    LittleFS.remove("/upload.tmp");
    uploadHasError = true;
    uploadMessage = "Upload bị hủy";
  }
}

static void restoreScreenAfterOtaError() {
  isOtaInProgress = false;
  if (!activeFile.isEmpty() && LittleFS.exists(activeFile)) {
    pendingDisplayFile = activeFile;
    triggerDisplayNow = true;
  } else {
    showStatus(tr("San sang", "Frame Ready"), TFT_GREEN);
  }
}

static void handleOtaUpload() {
  HTTPUpload &upload = server.upload();

  if (upload.status == UPLOAD_FILE_START) {
    otaOk = false;
    otaHasError = false;
    otaMessage = "OTA update failed";
    otaWrittenBytes = 0;
    otaLastPctShown = 255;

    if (!checkRequestAuthorized(true, &otaMessage)) {
      otaHasError = true;
      return;
    }

    if (isRemoteBusy) {
      otaHasError = true;
      otaMessage = "Khung đang đồng bộ từ xa, vui lòng thử lại sau vài giây!";
      return;
    }

    long cl = server.hasHeader("Content-Length") ? server.header("Content-Length").toInt() : 0;
    if (cl > (long)(MAX_OTA_SIZE + 8192)) {
      otaHasError = true;
      otaMessage = "File firmware vượt quá kích thước phân vùng OTA (1.25 MB)!";
      return;
    }
    otaTotalExpected = (cl > 256) ? (size_t)cl : MAX_OTA_SIZE;
    isOtaInProgress = true;
    stopAnimationPlayback();
    drawOtaProgressScreen(0, tr("Bat dau OTA...", "Starting OTA..."));
  } else if (upload.status == UPLOAD_FILE_WRITE) {
    if (otaHasError || upload.currentSize == 0) return;

    if (otaWrittenBytes == 0) {
      if (upload.buf[0] != 0xE9) {
        otaHasError = true;
        otaMessage = "File .bin không phải firmware ESP32-S2 hợp lệ (sai header 0xE9)!";
        restoreScreenAfterOtaError();
        return;
      }
      if (!Update.begin(UPDATE_SIZE_UNKNOWN, U_FLASH)) {
        otaHasError = true;
        otaMessage = "Không thể khởi tạo phân vùng Update Flash!";
        restoreScreenAfterOtaError();
        return;
      }
    }

    if (otaWrittenBytes + upload.currentSize > MAX_OTA_SIZE) {
      Update.abort();
      otaHasError = true;
      otaMessage = "Firmware quá lớn vượt giới hạn 1.25 MB!";
      restoreScreenAfterOtaError();
      return;
    }

    size_t w = Update.write(upload.buf, upload.currentSize);
    if (w != upload.currentSize) {
      Update.abort();
      otaHasError = true;
      otaMessage = "Lỗi ghi Flash OTA!";
      restoreScreenAfterOtaError();
      return;
    }
    otaWrittenBytes += w;

    uint8_t pct = (uint8_t)min(99UL, (unsigned long)((otaWrittenBytes * 100UL) / max((size_t)1024, otaTotalExpected)));
    if (otaLastPctShown == 255 || pct >= otaLastPctShown + 4) {
      otaLastPctShown = pct;
      drawOtaProgressScreen(pct, tr("Dang nap firmware...", "Flashing firmware..."));
    }
  } else if (upload.status == UPLOAD_FILE_END) {
    if (!otaHasError) {
      if (otaWrittenBytes < 1024) {
        Update.abort();
        otaHasError = true;
        otaMessage = "File firmware quá nhỏ hoặc rỗng!";
        restoreScreenAfterOtaError();
      } else if (Update.end(true)) {
        otaOk = true;
        otaMessage = "Cập nhật OTA thành công! Khung đang khởi động lại...";
        drawOtaProgressScreen(100, tr("Xong! Khoi dong lai...", "Success! Rebooting..."));
      } else {
        otaHasError = true;
        otaMessage = "Xác thực OTA thất bại (Update error #" + String(Update.getError()) + ")";
        restoreScreenAfterOtaError();
      }
    }
  } else if (upload.status == UPLOAD_FILE_ABORTED) {
    Update.abort();
    otaHasError = true;
    otaMessage = "Cập nhật OTA bị hủy giữa chừng";
    restoreScreenAfterOtaError();
  }
}

void setupWebRoutes() {
  const char *headerKeys[] = {"X-Frame-Key", "Content-Length"};
  server.collectHeaders(headerKeys, 2);

  server.on("/", HTTP_GET, handleRoot);
  server.on("/upload", HTTP_POST, []() {
    int code = uploadOk ? 200
                        : (uploadMessage.startsWith("Tam khoa")
                               ? 429
                               : (uploadMessage.startsWith("Unauthorized")
                                      ? 401
                                      : (uploadMessage.startsWith("Khung đang đồng bộ") ? 503 : 400)));
    server.send(code, "text/plain; charset=utf-8", uploadMessage);
    uploadOk = false;
    uploadHasError = false;
    uploadMessage = "No upload received";
  }, handleUpload);
  server.on("/ping", HTTP_GET, []() {
    touchNetworkActivity();
    server.send(200, "text/plain", "pong");
  });
  server.on("/api/info", HTTP_GET, handleInfo);
  server.on("/api/pair", HTTP_POST, handlePair);
  server.on("/api/gallery", HTTP_GET, handleGallery);
  server.on("/photo", HTTP_GET, handlePhoto);
  server.on("/api/select", HTTP_POST, handleSelect);
  server.on("/api/delete", HTTP_POST, handleDelete);
  server.on("/api/brightness", handleBrightness);
  server.on("/api/slideshow", HTTP_POST, handleSlideshow);
  server.on("/api/albums", HTTP_GET, handleAlbumsGet);
  server.on("/api/albums/save", HTTP_POST, handleAlbumsSave);
  server.on("/api/wifi/scan", HTTP_GET, handleWifiScan);
  server.on("/api/wifi/save", HTTP_POST, handleWifiSave);
  server.on("/api/wifi/clear", HTTP_POST, handleWifiClear);
  server.on("/api/qr", HTTP_POST, handleQr);
  server.on("/api/remote", HTTP_GET, handleRemoteGet);
  server.on("/api/remote/save", HTTP_POST, handleRemoteSave);
  server.on("/api/remote/check", HTTP_POST, handleRemoteCheck);
  server.on("/api/settings", HTTP_POST, handleSettingsSave);
  server.on("/api/ota", HTTP_POST, []() {
    int code = otaOk ? 200
                     : (otaMessage.startsWith("Tam khoa")
                            ? 429
                            : (otaMessage.startsWith("Unauthorized")
                                   ? 401
                                   : (otaMessage.startsWith("Khung đang đồng bộ") ? 503 : 400)));
    isOtaInProgress = false;
    server.sendHeader("Connection", "close");
    server.send(code, "text/plain; charset=utf-8", otaMessage);
    if (otaOk) {
      pendingRebootAt = millis() + 900;
    }
    otaOk = false;
    otaHasError = false;
    otaMessage = "No firmware received";
  }, handleOtaUpload);

#if PORTAL_FAKE_INTERNET
  server.on("/generate_204", HTTP_ANY, sendProbe204);
  server.on("/gen_204",      HTTP_ANY, sendProbe204);
  server.on("/mobile/status.php", HTTP_ANY, sendProbe204);
  server.on("/hotspot-detect.html", HTTP_ANY, []() {
    sendProbeText("text/html", "<HTML><HEAD><TITLE>Success</TITLE></HEAD><BODY>Success</BODY></HTML>");
  });
  server.on("/library/test/success.html", HTTP_ANY, []() {
    sendProbeText("text/html", "<HTML><HEAD><TITLE>Success</TITLE></HEAD><BODY>Success</BODY></HTML>");
  });
  server.on("/canonical.html", HTTP_ANY, []() {
    sendProbeText("text/html", "<HTML><HEAD><TITLE>Success</TITLE></HEAD><BODY>Success</BODY></HTML>");
  });
  server.on("/connecttest.txt", HTTP_ANY, []() { sendProbeText("text/plain", "Microsoft Connect Test"); });
  server.on("/ncsi.txt",        HTTP_ANY, []() { sendProbeText("text/plain", "Microsoft NCSI"); });
  server.on("/success.txt",     HTTP_ANY, []() { sendProbeText("text/plain", "success\n"); });
#endif

  server.onNotFound(handleCaptivePortal);
  server.begin();
}
