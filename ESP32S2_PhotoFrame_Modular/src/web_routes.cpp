#include "web_routes.h"
#include "config.h"
#include "app_state.h"
#include "display_mgr.h"
#include "storage_mgr.h"
#include "wifi_mgr.h"
#include "web_ui.h"
#include <WiFi.h>
#include <ESPmDNS.h>
#include <LittleFS.h>

static bool uploadOk = false;
static bool uploadHasError = false;
static String uploadMessage = "No upload";
static File uploadTempFile;
static size_t uploadWrittenBytes = 0;
static uint8_t uploadFirstFourBytes[4] = {0, 0, 0, 0};
static uint8_t uploadLastTwoBytes[2] = {0, 0};

static bool hasPairedKeys() {
  return pairedKeysRaw.length() > 0;
}

static bool isKeyValid(const String &key) {
  if (key.length() < 8) return false;
  int start = 0;
  while (start < (int)pairedKeysRaw.length()) {
    int nl = pairedKeysRaw.indexOf('\n', start);
    String line = (nl < 0) ? pairedKeysRaw.substring(start) : pairedKeysRaw.substring(start, nl);
    line.trim();
    if (line.length() > 0 && line == key) return true;
    if (nl < 0) break;
    start = nl + 1;
  }
  return false;
}

static bool isAuthorizedRequest() {
  if (!hasPairedKeys()) return true; // Chưa ghép đôi App nào -> cho phép tự do
  String k = server.hasHeader("X-Frame-Key") ? server.header("X-Frame-Key") : server.arg("key");
  k.trim();
  if (isKeyValid(k)) return true;
  server.send(401, "text/plain", "Unauthorized: Pair via QR first");
  return false;
}

static void handleRoot() {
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

static void handleGallery() {
  if (!isAuthorizedRequest()) return;
  std::vector<String> photos = listPhotos();
  size_t totalBytes = LittleFS.totalBytes();
  size_t usedBytes = LittleFS.usedBytes();
  staConnected = (WiFi.status() == WL_CONNECTED && !apRunning);
  String staIpStr = staConnected ? WiFi.localIP().toString() : "";

  String json = "{";
  json += "\"total\":" + String(totalBytes) + ",";
  json += "\"used\":" + String(usedBytes) + ",";
  json += "\"brightness\":" + String(currentBrightness) + ",";
  json += "\"slideshow\":" + String(slideshowEnabled ? "true" : "false") + ",";
  json += "\"slideSec\":" + String(slideshowSec) + ",";
  json += "\"slideRandom\":" + String(slideshowRandom ? "true" : "false") + ",";
  json += "\"staConnected\":" + String(staConnected ? "true" : "false") + ",";
  json += "\"apSsid\":\"" + jsonEscape(apSsid) + "\",";
  json += "\"staSsid\":\"" + jsonEscape(staSsid) + "\",";
  json += "\"staIp\":\"" + staIpStr + "\",";
  json += "\"items\":[";
  for (size_t i = 0; i < photos.size(); ++i) {
    if (i > 0) json += ",";
    String p = photos[i];
    size_t fSize = 0;
    File f = LittleFS.open(p, "r");
    if (f) { fSize = f.size(); f.close(); }
    bool isAnim = p.endsWith(".pfa");
    json += "{\"name\":\"" + p + "\",\"url\":\"/photo?name=" + p + "\",\"size\":" + String(fSize) + ",\"active\":" + String(p == activeFile ? "true" : "false") + ",\"anim\":" + String(isAnim ? "true" : "false") + "}";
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

  server.sendHeader("Cache-Control", "public, max-age=86400");
  server.sendHeader("Connection", "close");

  if (name.endsWith(".pfa")) {
    // Trích xuất frame 0 của file ảnh động .pfa để làm thumbnail JPEG cho App & Web
    uint8_t hdr[14];
    if (f.size() < 20 || f.read(hdr, 14) != 14 ||
        hdr[0] != 'P' || hdr[1] != 'F' || hdr[2] != 'A' || hdr[3] != '1') {
      f.close();
      server.send(400, "text/plain", "Invalid PFA");
      return;
    }
    uint32_t frame0Size = (uint32_t)hdr[10] |
                          ((uint32_t)hdr[11] << 8) |
                          ((uint32_t)hdr[12] << 16) |
                          ((uint32_t)hdr[13] << 24);
    if (frame0Size < 64 || 14 + frame0Size > f.size()) {
      f.close();
      server.send(400, "text/plain", "Corrupt PFA frame");
      return;
    }
    server.setContentLength(frame0Size);
    server.send(200, "image/jpeg", "");
    uint8_t buf[1024];
    uint32_t left = frame0Size;
    while (left > 0) {
      size_t toRead = left > sizeof(buf) ? sizeof(buf) : left;
      size_t n = f.read(buf, toRead);
      if (n == 0) break;
      server.client().write(buf, n);
      left -= (uint32_t)n;
    }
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
      showStatus("Khong co anh", TFT_YELLOW);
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
    tft.setBrightness(brightnessToPwm(currentBrightness));
#endif
    if (server.arg("save") == "1") {
      prefs.putUChar("bright", currentBrightness);
    }
  }
  server.send(200, "text/plain", String(currentBrightness));
}

static void handleSlideshow() {
  if (!isAuthorizedRequest()) return;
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
    if (want && listPhotos().size() < 2) {
      slideshowEnabled = false;
      prefs.putBool("slide", false);
      server.send(400, "text/plain", "Cần ít nhất 2 ảnh để trình chiếu");
      return;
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
    triggerQrClose = true;
  } else {
    drawAppPairQrScreen();
  }
  server.send(200, "text/plain", "OK");
}

static void handleInfo() {
  staConnected = (WiFi.status() == WL_CONNECTED && !apRunning);
  String staIpStr = staConnected ? WiFi.localIP().toString() : "";
  String json = "{";
  json += "\"name\":\"ESP32-S2 PhotoFrame\",";
  json += "\"apSsid\":\"" + jsonEscape(apSsid) + "\",";
  json += "\"staConnected\":" + String(staConnected ? "true" : "false") + ",";
  json += "\"staSsid\":\"" + jsonEscape(staSsid) + "\",";
  json += "\"staIp\":\"" + staIpStr + "\",";
  json += "\"paired\":" + String(hasPairedKeys() ? "true" : "false");
  json += "}";
  server.sendHeader("Cache-Control", "no-store");
  server.send(200, "application/json", json);
}

static void handlePair() {
  if (qrMode != QR_APP_PAIR || currentPairPin.isEmpty()) {
    server.send(403, "text/plain; charset=utf-8", "Hãy giữ nút BOOT 3s trên khung ảnh để mở QR ghép đôi!");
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
                  "Nhập sai PIN quá 5 lần! Đã hủy mã QR, hãy giữ nút BOOT 3s trên khung để tạo mã mới.");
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

    if (hasPairedKeys()) {
      String k = server.hasHeader("X-Frame-Key") ? server.header("X-Frame-Key") : server.arg("key");
      k.trim();
      if (!isKeyValid(k)) {
        uploadHasError = true;
        uploadMessage = "Unauthorized: Pair via QR first";
        return;
      }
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

void setupWebRoutes() {
  const char *headerKeys[] = {"X-Frame-Key", "Content-Length"};
  server.collectHeaders(headerKeys, 2);

  server.on("/", HTTP_GET, handleRoot);
  server.on("/upload", HTTP_POST, []() {
    int code = uploadOk ? 200 : (uploadMessage.startsWith("Unauthorized") ? 401 : (uploadMessage.startsWith("Khung đang đồng bộ") ? 503 : 400));
    server.send(code, "text/plain; charset=utf-8", uploadMessage);
    uploadOk = false;
    uploadHasError = false;
    uploadMessage = "No upload received";
  }, handleUpload);
  server.on("/ping", HTTP_GET, []() {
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
  server.on("/api/wifi/scan", HTTP_GET, handleWifiScan);
  server.on("/api/wifi/save", HTTP_POST, handleWifiSave);
  server.on("/api/wifi/clear", HTTP_POST, handleWifiClear);
  server.on("/api/qr", HTTP_POST, handleQr);
  server.on("/api/remote", HTTP_GET, handleRemoteGet);
  server.on("/api/remote/save", HTTP_POST, handleRemoteSave);
  server.on("/api/remote/check", HTTP_POST, handleRemoteCheck);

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
