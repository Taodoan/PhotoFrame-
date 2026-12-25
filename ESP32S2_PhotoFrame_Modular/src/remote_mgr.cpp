#include "remote_mgr.h"
#include "config.h"
#include "app_state.h"
#include "storage_mgr.h"
#include "display_mgr.h"
#include "wifi_mgr.h"
#include "power_mgr.h"
#include <WiFi.h>
#include <WiFiClientSecure.h>
#include <LittleFS.h>

static uint32_t lastRemotePollAt = 0;

enum RemoteDlStatus {
  REMOTE_DL_OK = 0,
  REMOTE_DL_NET_ERR = 1,
  REMOTE_DL_TOO_LARGE = 2,
  REMOTE_DL_FS_FULL = 3
};

// Nhường CPU xen kẽ khi chờ socket TLS để GIF không khựng, nút BOOT và HTTP LAN vẫn phản hồi mượt
static void remoteCooperativeYield() {
  checkPowerSwitch();
  checkBootButton();
  if (dnsPortalRunning) {
    dnsServer.processNextRequest();
  }
  server.handleClient();
  if (bootMenuState == MENU_NONE && qrMode == QR_NONE && ESP.getFreeHeap() >= 44000) {
    tickAnimation();
  }
  delay(2);
}

// Kiểm tra và dọn bộ đệm tạm trước khi mở kết nối mbedTLS (~40KB RAM trên ESP32-S2 không PSRAM)
static bool ensureHeapForTls() {
  if (ESP.getFreeHeap() < 60000 || ESP.getMaxAllocHeap() < 38000) {
    releaseAnimationBuffer();
  }
  return ESP.getFreeHeap() >= 48000 && ESP.getMaxAllocHeap() >= 34000;
}

// Kiểm tra danh sách Chat ID hợp lệ (bắt buộc không rỗng; hỗ trợ nhiều ID ngăn cách bởi ',' hoặc ';')
static bool hasConfiguredChatIds(const String &rawList) {
  for (size_t i = 0; i < rawList.length(); ++i) {
    char c = rawList[i];
    if (c >= '0' && c <= '9') return true;
  }
  return false;
}

static String urlEncodeSimple(const String &s) {
  String out = "";
  const char *hex = "0123456789ABCDEF";
  for (size_t i = 0; i < s.length(); ++i) {
    uint8_t c = (uint8_t)s[i];
    if ((c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') ||
        (c >= '0' && c <= '9') || c == '-' || c == '_' || c == '.' || c == '~') {
      out += (char)c;
    } else if (c == ' ') {
      out += '+';
    } else {
      out += '%';
      out += hex[(c >> 4) & 0x0F];
      out += hex[c & 0x0F];
    }
  }
  return out;
}

static void httpsSendTelegramReply(int64_t chatId, const String &text) {
  if (chatId == 0 || tgBotToken.length() < 15 || text.isEmpty()) return;
  if (!ensureHeapForTls()) return;
  WiFiClientSecure client;
  client.setInsecure();
  client.setTimeout(4);
  if (!client.connect("api.telegram.org", 443)) return;

  String path = "/bot" + tgBotToken + "/sendMessage?chat_id=" +
                String((long long)chatId) + "&text=" + urlEncodeSimple(text);
  client.print(String("GET ") + path +
               " HTTP/1.0\r\nHost: api.telegram.org\r\nConnection: close\r\n\r\n");
  uint32_t t0 = millis();
  while ((client.connected() || client.available()) && (millis() - t0 < 2500)) {
    while (client.available()) client.read();
    remoteCooperativeYield();
  }
  client.stop();
}

static String handleTelegramBotCommand(const String &cmdLine) {
  String cmd = cmdLine;
  cmd.trim();
  String lower = cmd;
  lower.toLowerCase();

  if (lower == "/start" || lower == "/help") {
    return "PhotoFrame v" + String(FW_VERSION) + ":\n"
           "/status - Trang thai khung\n"
           "/next - Chuyen anh ke tiep\n"
           "/prev - Quay lai anh truoc\n"
           "/bright <0-100> - Do sang\n"
           "/slide on|off - Trinh chieu\n"
           "/rot <0|90|180|270> - Xoay man\n"
           "/night on|off - Ngu dem NTP\n"
           "/reboot - Khoi dong lai khung";
  }

  if (lower == "/status") {
    std::vector<String> photos = listPhotos();
    size_t freeKb = getFreeStorageBytes() / 1024;
    String ip = WiFi.localIP().toString();
    uint8_t hh = 0, mm = 0;
    String timeStr = "chua dong bo";
    if (getSyncedTimeHm(hh, mm)) {
      char tb[8];
      snprintf(tb, sizeof(tb), "%02u:%02u", (unsigned)hh, (unsigned)mm);
      timeStr = String(tb);
    }
    BatteryStatus bat = readBatteryStatus();
    String batStr = bat.connected
                        ? (String(bat.percent) + "% (" + String(bat.milliVolts / 1000.0f, 2) + "V)")
                        : String("Chua gan");
    return "PhotoFrame v" + String(FW_VERSION) + "\n"
           "Wi-Fi: " + staSsid + " (" + ip + ")\n"
           "Pin: " + batStr + "\n"
           "Anh: " + String(photos.size()) + " | Trong: " + String(freeKb) + " KB\n"
           "Do sang: " + String(currentBrightness) + "% | Xoay: " + String((int)(displayRotation % 4) * 90) + " deg\n"
           "Slide: " + String(slideshowEnabled ? "ON" : "OFF") +
           " | Ngu dem: " + String(nightModeEnabled ? "ON" : "OFF") +
           " | Eco: " + String(ecoModeEnabled ? (String(ecoIdleMin) + "p") : String("OFF")) +
           " | Gio: " + timeStr;
  }

  if (lower == "/next" || lower == "/prev") {
    std::vector<String> photos = listPhotos();
    if (photos.empty()) {
      return "Khung hien chua co anh nao!";
    }
    size_t idx = 0;
    for (size_t i = 0; i < photos.size(); ++i) {
      if (photos[i] == activeFile) {
        idx = i;
        break;
      }
    }
    size_t targetIdx = (lower == "/next")
                           ? ((idx + 1) % photos.size())
                           : ((idx + photos.size() - 1) % photos.size());
    activeFile = photos[targetIdx];
    pendingDisplayFile = activeFile;
    triggerDisplayNow = true;
    lastSlideshowAt = millis();
    prefs.putString("active", activeFile);
    return "Da chuyen anh: " + activeFile.substring(1);
  }

  if (lower == "/reboot") {
    pendingRebootAt = millis() + 1200UL;
    return "Dang khoi dong lai khung anh...";
  }

  if (lower.startsWith("/bright")) {
    String arg = cmd.substring(7);
    arg.trim();
    if (arg.isEmpty()) return "Cu phap: /bright <0-100>";
    int val = constrain(arg.toInt(), 0, 100);
    currentBrightness = (uint8_t)val;
    prefs.putUChar("bright", currentBrightness);
#if TFT_BL_PIN >= 0
    tft.setBrightness(brightnessToPwm(currentBrightness));
#endif
    return "Da dat do sang: " + String(currentBrightness) + "%";
  }

  if (lower.startsWith("/slide")) {
    String arg = lower.substring(6);
    arg.trim();
    if (arg == "on" || arg == "1") {
      if (listPhotos().size() < 2) {
        return "Can it nhat 2 anh de bat Slideshow!";
      }
      slideshowEnabled = true;
      prefs.putBool("slide", true);
      lastSlideshowAt = millis();
      return "Slideshow: ON";
    }
    if (arg == "off" || arg == "0") {
      slideshowEnabled = false;
      prefs.putBool("slide", false);
      return "Slideshow: OFF";
    }
    return "Cu phap: /slide on | off";
  }

  if (lower.startsWith("/rot")) {
    String arg = cmd.substring(4);
    arg.trim();
    if (arg.isEmpty()) return "Cu phap: /rot <0|90|180|270>";
    int r = arg.toInt();
    uint8_t rotIdx = (r >= 90) ? (uint8_t)((r / 90) % 4) : (uint8_t)constrain(r, 0, 3);
    displayRotation = rotIdx;
    prefs.putUChar("rot", displayRotation);
    applyDisplayRotation(displayRotation, true);
    return "Da xoay man hinh: " + String((int)(displayRotation % 4) * 90) + " deg";
  }

  if (lower.startsWith("/night")) {
    String arg = lower.substring(6);
    arg.trim();
    if (arg == "on" || arg == "1") {
      nightModeEnabled = true;
      prefs.putBool("night_en", true);
      evaluateNightModeNow();
      refreshBacklightNow();
      return "Ngu dem NTP: ON";
    }
    if (arg == "off" || arg == "0") {
      nightModeEnabled = false;
      prefs.putBool("night_en", false);
      evaluateNightModeNow();
      refreshBacklightNow();
      return "Ngu dem NTP: OFF";
    }
    return "Cu phap: /night on | off";
  }

  return "";
}

static bool isChatIdAllowed(int64_t msgChatId, const String &rawList) {
  if (msgChatId == 0 || !hasConfiguredChatIds(rawList)) return false;
  String target = String((long long)msgChatId);
  int start = 0;
  const int len = (int)rawList.length();
  while (start < len) {
    int sep = -1;
    for (int i = start; i < len; ++i) {
      char c = rawList[i];
      if (c == ',' || c == ';' || c == '\n') {
        sep = i;
        break;
      }
    }
    String token = (sep < 0) ? rawList.substring(start) : rawList.substring(start, sep);
    token.trim();
    if (!token.isEmpty() && token == target) {
      return true;
    }
    if (sep < 0) break;
    start = sep + 1;
  }
  return false;
}

// Loại bỏ khối "reply_to_message":{...} khỏi chuỗi JSON để không đọc nhầm tin nhắn trích dẫn cũ
static String stripReplyToMessageBlock(const String &json) {
  int keyPos = json.indexOf("\"reply_to_message\":");
  if (keyPos < 0) return json;
  int braceStart = json.indexOf('{', keyPos + 19);
  if (braceStart < 0) return json;

  int depth = 0;
  bool inStr = false;
  int braceEnd = -1;
  for (int i = braceStart; i < (int)json.length(); ++i) {
    char c = json[i];
    if (inStr) {
      if (c == '\\' && i + 1 < (int)json.length()) {
        ++i;
      } else if (c == '"') {
        inStr = false;
      }
    } else {
      if (c == '"') {
        inStr = true;
      } else if (c == '{') {
        ++depth;
      } else if (c == '}') {
        --depth;
        if (depth == 0) {
          braceEnd = i;
          break;
        }
      }
    }
  }
  if (braceEnd < 0) return json;

  int cutEnd = braceEnd + 1;
  while (cutEnd < (int)json.length() && (json[cutEnd] == ' ' || json[cutEnd] == ',')) {
    ++cutEnd;
  }
  return json.substring(0, keyPos) + json.substring(cutEnd);
}

// Chuyển chữ Tiếng Việt UTF-8 không dấu gọn nhẹ để hiển thị rõ trên font LCD khi nhắn thẳng từ Telegram
static String foldViToAscii(const String &src) {
  static const char *const pairs[][2] = {
    {"á","a"},{"à","a"},{"ả","a"},{"ã","a"},{"ạ","a"},
    {"ă","a"},{"ắ","a"},{"ằ","a"},{"ẳ","a"},{"ẵ","a"},{"ặ","a"},
    {"â","a"},{"ấ","a"},{"ầ","a"},{"ẩ","a"},{"ẫ","a"},{"ậ","a"},
    {"Á","A"},{"À","A"},{"Ả","A"},{"Ã","A"},{"Ạ","A"},
    {"Ă","A"},{"Ắ","A"},{"Ằ","A"},{"Ẳ","A"},{"Ẵ","A"},{"Ặ","A"},
    {"Â","A"},{"Ấ","A"},{"Ầ","A"},{"Ẩ","A"},{"Ẫ","A"},{"Ậ","A"},
    {"đ","d"},{"Đ","D"},
    {"é","e"},{"è","e"},{"ẻ","e"},{"ẽ","e"},{"ẹ","e"},
    {"ê","e"},{"ế","e"},{"ề","e"},{"ể","e"},{"ễ","e"},{"ệ","e"},
    {"É","E"},{"È","E"},{"Ẻ","E"},{"Ẽ","E"},{"Ẹ","E"},
    {"Ê","E"},{"Ế","E"},{"Ề","E"},{"Ể","E"},{"Ễ","E"},{"Ệ","E"},
    {"í","i"},{"ì","i"},{"ỉ","i"},{"ĩ","i"},{"ị","i"},
    {"Í","I"},{"Ì","I"},{"Ỉ","I"},{"Ĩ","I"},{"Ị","I"},
    {"ó","o"},{"ò","o"},{"ỏ","o"},{"õ","o"},{"ọ","o"},
    {"ô","o"},{"ố","o"},{"ồ","o"},{"ổ","o"},{"ỗ","o"},{"ộ","o"},
    {"ơ","o"},{"ớ","o"},{"ờ","o"},{"ở","o"},{"ỡ","o"},{"ợ","o"},
    {"Ó","O"},{"Ò","O"},{"Ỏ","O"},{"Õ","O"},{"Ọ","O"},
    {"Ô","O"},{"Ố","O"},{"Ồ","O"},{"Ổ","O"},{"Ỗ","O"},{"Ộ","O"},
    {"Ơ","O"},{"Ớ","O"},{"Ờ","O"},{"Ở","O"},{"Ỡ","O"},{"Ợ","O"},
    {"ú","u"},{"ù","u"},{"ủ","u"},{"ũ","u"},{"ụ","u"},
    {"ư","u"},{"ứ","u"},{"ừ","u"},{"ử","u"},{"ữ","u"},{"ự","u"},
    {"Ú","U"},{"Ù","U"},{"Ũ","U"},{"Ủ","U"},{"Ụ","U"},
    {"Ư","U"},{"Ứ","U"},{"Ừ","U"},{"Ử","U"},{"Ữ","U"},{"Ự","U"},
    {"ý","y"},{"ỳ","y"},{"ỷ","y"},{"ỹ","y"},{"ỵ","y"},
    {"Ý","Y"},{"Ỳ","Y"},{"Ỷ","Y"},{"Ỹ","Y"},{"Ỵ","Y"}
  };
  String s = src;
  for (size_t i = 0; i < sizeof(pairs) / sizeof(pairs[0]); ++i) {
    s.replace(pairs[i][0], pairs[i][1]);
  }
  String out = "";
  for (size_t i = 0; i < s.length(); ++i) {
    uint8_t c = (uint8_t)s[i];
    if (c >= 32 && c <= 126) out += (char)c;
  }
  out.trim();
  return out;
}

static String extractJsonString(const String &json, const char *key, int fromIdx = 0) {
  String pat = String("\"") + key + "\":\"";
  int p = json.indexOf(pat, fromIdx);
  if (p < 0) return "";
  p += pat.length();
  String out = "";
  while (p < (int)json.length()) {
    char c = json[p++];
    if (c == '\\' && p < (int)json.length()) {
      char esc = json[p++];
      if (esc == 'n') out += ' ';
      else if (esc == '/') out += '/';
      else if (esc == '"' || esc == '\\') out += esc;
      else if (esc == 'u' && p + 4 <= (int)json.length()) {
        uint16_t code = (uint16_t)strtol(json.substring(p, p + 4).c_str(), nullptr, 16);
        p += 4;
        if (code < 0x80) {
          out += (char)code;
        } else if (code < 0x800) {
          out += (char)(0xC0 | (code >> 6));
          out += (char)(0x80 | (code & 0x3F));
        } else {
          out += (char)(0xE0 | (code >> 12));
          out += (char)(0x80 | ((code >> 6) & 0x3F));
          out += (char)(0x80 | (code & 0x3F));
        }
      }
    } else if (c == '"') {
      break;
    } else {
      out += c;
    }
  }
  return out;
}

static int64_t extractJsonInt64(const String &json, const char *key, int fromIdx = 0) {
  String pat = String("\"") + key + "\":";
  int p = json.indexOf(pat, fromIdx);
  if (p < 0) return 0;
  p += pat.length();
  while (p < (int)json.length() && json[p] == ' ') p++;
  bool neg = false;
  if (p < (int)json.length() && json[p] == '-') {
    neg = true;
    p++;
  }
  int64_t val = 0;
  bool any = false;
  while (p < (int)json.length() && json[p] >= '0' && json[p] <= '9') {
    any = true;
    val = val * 10 + (json[p] - '0');
    p++;
  }
  if (!any) return 0;
  return neg ? -val : val;
}

static bool httpsGetText(const String &path, String &outBody, size_t maxBytes = 8192) {
  if (!ensureHeapForTls()) {
    return false;
  }
  WiFiClientSecure client;
  client.setInsecure();
  client.setTimeout(4);
  if (!client.connect("api.telegram.org", 443)) {
    return false;
  }
  client.print(String("GET ") + path + " HTTP/1.0\r\nHost: api.telegram.org\r\nConnection: close\r\n\r\n");

  uint32_t t0 = millis();
  uint32_t lastDataAt = t0;
  uint32_t lastYieldAt = t0;
  bool headerDone = false;
  String line = "";
  int statusCode = 0;
  size_t contentLength = 0;

  while ((client.connected() || client.available()) &&
         (millis() - lastDataAt < 4500) &&
         (millis() - t0 < 7500)) {
    if (!client.available()) {
      remoteCooperativeYield();
      lastYieldAt = millis();
      continue;
    }
    lastDataAt = millis();
    if (!headerDone) {
      line = client.readStringUntil('\n');
      if (statusCode == 0 && line.startsWith("HTTP/")) {
        statusCode = line.substring(9, 12).toInt();
      } else if (line.startsWith("Content-Length:") || line.startsWith("content-length:")) {
        String clStr = line.substring(15);
        clStr.trim();
        long clVal = clStr.toInt();
        if (clVal > 0) contentLength = (size_t)clVal;
      }
      if (line == "\r" || line.length() == 0) {
        headerDone = true;
        if (contentLength > 0 && contentLength <= maxBytes) {
          outBody.reserve(contentLength + 16);
        }
      }
    } else {
      char buf[256];
      int n = client.readBytes(buf, sizeof(buf) - 1);
      if (n > 0) {
        buf[n] = '\0';
        outBody += buf;
        if (outBody.length() >= maxBytes) break;
      }
    }
    if (millis() - lastYieldAt >= 15) {
      remoteCooperativeYield();
      lastYieldAt = millis();
    }
  }
  client.stop();
  if (statusCode != 200) return false;
  if (contentLength > 0 && contentLength <= maxBytes && outBody.length() < contentLength) {
    return false; // Đứt mạng giữa chừng khi đọc JSON
  }
  return true;
}

static RemoteDlStatus httpsDownloadToTemp(
    const String &path,
    size_t hintedSize,
    size_t &outWritten,
    uint8_t first4[4],
    uint8_t last2[2]) {
  outWritten = 0;
  if (!ensureHeapForTls()) {
    return REMOTE_DL_NET_ERR;
  }

  WiFiClientSecure client;
  client.setInsecure();
  client.setTimeout(5);
  if (!client.connect("api.telegram.org", 443)) {
    return REMOTE_DL_NET_ERR;
  }
  client.print(String("GET ") + path + " HTTP/1.0\r\nHost: api.telegram.org\r\nConnection: close\r\n\r\n");

  int statusCode = 0;
  bool headerDone = false;
  size_t contentLength = 0;
  uint32_t t0 = millis();
  uint32_t lastDataAt = t0;

  while ((client.connected() || client.available()) &&
         !headerDone &&
         (millis() - lastDataAt < 5000) &&
         (millis() - t0 < 7500)) {
    if (!client.available()) {
      remoteCooperativeYield();
      continue;
    }
    lastDataAt = millis();
    String line = client.readStringUntil('\n');
    if (statusCode == 0 && line.startsWith("HTTP/")) {
      statusCode = line.substring(9, 12).toInt();
    } else if (line.startsWith("Content-Length:") || line.startsWith("content-length:")) {
      String clStr = line.substring(15);
      clStr.trim();
      long clVal = clStr.toInt();
      if (clVal > 0) contentLength = (size_t)clVal;
    }
    if (line == "\r" || line.length() == 0) {
      headerDone = true;
    }
  }
  if (statusCode != 200) {
    client.stop();
    return REMOTE_DL_NET_ERR;
  }
  if (contentLength > MAX_UPLOAD_SIZE) {
    client.stop();
    return REMOTE_DL_TOO_LARGE;
  }

  LittleFS.remove("/upload.tmp");
  size_t expectedBytes = (contentLength > 0) ? contentLength : (hintedSize > 0 ? hintedSize : 65536);
  if (!ensureFreeSpaceFifo(expectedBytes + FS_SAFETY_MARGIN)) {
    client.stop();
    return REMOTE_DL_FS_FULL;
  }

  File f = LittleFS.open("/upload.tmp", "w");
  if (!f) {
    client.stop();
    return REMOTE_DL_FS_FULL;
  }

  uint8_t buf[1024];
  uint32_t lastYieldAt = millis();
  while ((client.connected() || client.available()) &&
         (millis() - lastDataAt < 5500) &&
         (millis() - t0 < 18000)) {
    int avail = client.available();
    if (avail <= 0) {
      remoteCooperativeYield();
      lastYieldAt = millis();
      continue;
    }
    lastDataAt = millis();
    int toRead = avail > (int)sizeof(buf) ? (int)sizeof(buf) : avail;
    int n = client.read(buf, toRead);
    if (n <= 0) continue;

    if (outWritten + (size_t)n > MAX_UPLOAD_SIZE) {
      f.close();
      LittleFS.remove("/upload.tmp");
      client.stop();
      return REMOTE_DL_TOO_LARGE;
    }
    if (getFreeStorageBytes() < (size_t)n + 8192) {
      if (!ensureFreeSpaceFifo((size_t)n + FS_SAFETY_MARGIN)) {
        f.close();
        LittleFS.remove("/upload.tmp");
        client.stop();
        return REMOTE_DL_FS_FULL;
      }
    }

    for (int i = 0; i < n && (outWritten + (size_t)i) < 4; ++i) {
      first4[outWritten + i] = buf[i];
    }
    if (n >= 2) {
      last2[0] = buf[n - 2];
      last2[1] = buf[n - 1];
    } else if (n == 1) {
      last2[0] = last2[1];
      last2[1] = buf[0];
    }
    if (f.write(buf, n) != (size_t)n) {
      f.close();
      LittleFS.remove("/upload.tmp");
      client.stop();
      return REMOTE_DL_FS_FULL;
    }
    outWritten += (size_t)n;

    if (contentLength > 0 && outWritten >= contentLength) {
      break;
    }
    if (millis() - lastYieldAt >= 15) {
      remoteCooperativeYield();
      lastYieldAt = millis();
    }
  }

  f.close();
  client.stop();

  // Nếu chưa tải đủ Content-Length thì là rớt mạng giữa chừng -> giữ nguyên offset để tự tải lại
  if ((contentLength > 0 && outWritten != contentLength) || outWritten < 64) {
    LittleFS.remove("/upload.tmp");
    return REMOTE_DL_NET_ERR;
  }
  return REMOTE_DL_OK;
}

static String pickBestTelegramPhotoId(const String &json, size_t &outFileSize, bool &sawOversizePhoto) {
  outFileSize = 0;
  sawOversizePhoto = false;
  int pArr = json.indexOf("\"photo\":[");
  if (pArr < 0) return "";
  int endArr = json.indexOf("]", pArr);
  if (endArr < 0) endArr = json.length();

  String bestId = "";
  int bestW = 0;
  size_t bestSize = 0;
  int cur = pArr;
  while (cur < endArr) {
    int fPos = json.indexOf("\"file_id\":\"", cur);
    if (fPos < 0 || fPos >= endArr) break;
    String fid = extractJsonString(json, "file_id", fPos - 2);
    int w = (int)extractJsonInt64(json, "width", fPos);
    int64_t fsize = extractJsonInt64(json, "file_size", fPos);
    if (!fid.isEmpty()) {
      if (fsize > 0 && fsize <= MAX_UPLOAD_SIZE) {
        // Ưu tiên ảnh cỡ <= 320px của Telegram để sắc nét vừa khít màn 240x240 mà tải cực nhanh
        if (bestId.isEmpty() || (w <= 320 && w >= bestW)) {
          bestId = fid;
          bestW = w;
          bestSize = (size_t)fsize;
        }
      } else if (fsize > MAX_UPLOAD_SIZE) {
        sawOversizePhoto = true;
      }
    }
    cur = fPos + 12;
  }
  outFileSize = bestSize;
  return bestId;
}

static void commitTelegramOffset(int64_t updId) {
  if (updId > 0) {
    tgUpdateOffset = updId + 1;
    prefs.putLong64("tg_offset", tgUpdateOffset);
  }
}

bool checkTelegramUpdatesNow() {
  if (isRemoteBusy) return false;
  if (tgBotToken.length() < 15 || WiFi.status() != WL_CONNECTED || apRunning) {
    return false;
  }
  if (!hasConfiguredChatIds(tgChatId)) {
    remoteLastStatus = "Chua nhap Chat ID duoc phep gui!";
    return false;
  }
  if (!ensureHeapForTls()) {
    remoteLastStatus = "RAM thap, tam hoan dong bo";
    return false;
  }

  isRemoteBusy = true;

  String url = "/bot" + tgBotToken + "/getUpdates?limit=1&timeout=0";
  if (tgUpdateOffset > 0) {
    url += "&offset=" + String((long long)tgUpdateOffset);
  }

  String rawBody = "";
  if (!httpsGetText(url, rawBody, 8192)) {
    remoteLastStatus = "Loi ket noi Telegram";
    isRemoteBusy = false;
    return false;
  }

  int updIdx = rawBody.indexOf("\"update_id\":");
  if (updIdx < 0) {
    remoteLastStatus = "Da dong bo (Khong co tin moi)";
    isRemoteBusy = false;
    return true;
  }

  int64_t updId = extractJsonInt64(rawBody, "update_id", updIdx - 2);
  String body = stripReplyToMessageBlock(rawBody);

  int chatIdx = body.indexOf("\"chat\":{");
  int64_t msgChatId = (chatIdx >= 0) ? extractJsonInt64(body, "id", chatIdx) : 0;
  if (!isChatIdAllowed(msgChatId, tgChatId)) {
    commitTelegramOffset(updId);
    remoteLastStatus = "Chan tin tu Chat ID la";
    isRemoteBusy = false;
    return true;
  }

  // 1. Kiểm tra file đính kèm (.jpg / .pfa gửi chuẩn từ App) hoặc ảnh nén từ chat Telegram
  String fileId = "";
  size_t expectedFileSize = 0;
  bool rejectedOversize = false;

  int docIdx = body.indexOf("\"document\":{");
  if (docIdx >= 0) {
    int64_t docSize = extractJsonInt64(body, "file_size", docIdx);
    if (docSize > 0 && docSize <= MAX_UPLOAD_SIZE) {
      fileId = extractJsonString(body, "file_id", docIdx);
      expectedFileSize = (size_t)docSize;
    } else if (docSize > MAX_UPLOAD_SIZE) {
      rejectedOversize = true;
    }
  }
  if (fileId.isEmpty()) {
    bool oversizePhoto = false;
    fileId = pickBestTelegramPhotoId(body, expectedFileSize, oversizePhoto);
    if (oversizePhoto && fileId.isEmpty()) {
      rejectedOversize = true;
    }
  }

  if (fileId.isEmpty() && rejectedOversize) {
    commitTelegramOffset(updId);
    remoteLastStatus = "Bo qua file tu xa > 300KB";
    isRemoteBusy = false;
    return false;
  }

  String rawCaption = extractJsonString(body, "caption");
  if (rawCaption == "#pf") rawCaption = ""; // Ảnh từ App đã nhúng chữ trực tiếp lên ảnh
  String asciiCaption = foldViToAscii(rawCaption);

  if (!fileId.isEmpty()) {
    String infoBody = "";
    if (!httpsGetText("/bot" + tgBotToken + "/getFile?file_id=" + fileId, infoBody, 2048)) {
      // Lỗi mạng tạm thời -> KHÔNG tăng offset để lần sau tự tải lại ảnh này
      remoteLastStatus = "Loi mang khi lay duong dan file (se thu lai)";
      isRemoteBusy = false;
      return false;
    }
    String filePath = extractJsonString(infoBody, "file_path");
    if (filePath.isEmpty()) {
      commitTelegramOffset(updId);
      remoteLastStatus = "Khong tim thay file_path";
      isRemoteBusy = false;
      return false;
    }

    size_t written = 0;
    uint8_t first4[4] = {0, 0, 0, 0};
    uint8_t last2[2] = {0, 0};
    RemoteDlStatus dlStatus = httpsDownloadToTemp(
        "/file/bot" + tgBotToken + "/" + filePath,
        expectedFileSize,
        written,
        first4,
        last2);

    if (dlStatus == REMOTE_DL_NET_ERR) {
      // Đứt mạng giữa chừng -> giữ nguyên offset để tự tải lại không mất ảnh
      remoteLastStatus = "Tai anh tu xa bi ngat mang (se thu lai)";
      isRemoteBusy = false;
      return false;
    }
    if (dlStatus == REMOTE_DL_TOO_LARGE) {
      commitTelegramOffset(updId);
      remoteLastStatus = "Bo qua file tu xa > 300KB";
      isRemoteBusy = false;
      return false;
    }
    if (dlStatus == REMOTE_DL_FS_FULL) {
      remoteLastStatus = "Bo nho Flash khong du dung luong";
      isRemoteBusy = false;
      return false;
    }

    bool isPfa = (first4[0] == 'P' && first4[1] == 'F' && first4[2] == 'A' && first4[3] == '1');
    bool isJpg = (first4[0] == 0xFF && first4[1] == 0xD8 && first4[2] == 0xFF &&
                  last2[0] == 0xFF && last2[1] == 0xD9);

    if (isPfa && validatePfaFile("/upload.tmp")) {
      String dest = nextMediaFilename(".pfa");
      if (!dest.isEmpty() && LittleFS.rename("/upload.tmp", dest)) {
        if (!asciiCaption.isEmpty()) {
          File nf = LittleFS.open(notePathForMedia(dest), "w");
          if (nf) { nf.print(asciiCaption); nf.close(); }
        }
        activeFile = dest;
        pendingDisplayFile = dest;
        triggerDisplayNow = true;
        lastSlideshowAt = millis();
        prefs.putString("active", activeFile);
        if (slideshowEnabled && listPhotos().size() >= 2) {
          prefs.putBool("slide", true);
        }
        commitTelegramOffset(updId);
        remoteLastStatus = "Da nhan anh dong: " + dest.substring(1);
        isRemoteBusy = false;
        return true;
      }
      LittleFS.remove("/upload.tmp");
      remoteLastStatus = "Loi luu file anh dong";
      isRemoteBusy = false;
      return false;
    } else if (isJpg) {
      String dest = nextMediaFilename(".jpg");
      if (!dest.isEmpty() && LittleFS.rename("/upload.tmp", dest)) {
        if (!asciiCaption.isEmpty()) {
          File nf = LittleFS.open(notePathForMedia(dest), "w");
          if (nf) { nf.print(asciiCaption); nf.close(); }
        }
        activeFile = dest;
        pendingDisplayFile = dest;
        triggerDisplayNow = true;
        lastSlideshowAt = millis();
        prefs.putString("active", activeFile);
        commitTelegramOffset(updId);
        remoteLastStatus = "Da nhan anh moi: " + dest.substring(1);
        isRemoteBusy = false;
        return true;
      }
      LittleFS.remove("/upload.tmp");
      remoteLastStatus = "Loi luu anh moi";
      isRemoteBusy = false;
      return false;
    }

    LittleFS.remove("/upload.tmp");
    commitTelegramOffset(updId);
    remoteLastStatus = "Dinh dang file tu xa khong hop le";
    isRemoteBusy = false;
    return false;
  }

  // 2. Nếu là lệnh điều khiển Telegram (/status, /bright, /slide, /rot, /night) hoặc lời nhắn chữ
  String rawText = extractJsonString(body, "text");
  if (!rawText.isEmpty() && rawText.startsWith("/")) {
    String reply = handleTelegramBotCommand(rawText);
    commitTelegramOffset(updId);
    if (!reply.isEmpty()) {
      httpsSendTelegramReply(msgChatId, reply);
      remoteLastStatus = "Da xu ly lenh: " + rawText;
    }
    isRemoteBusy = false;
    return true;
  }
  if (!rawText.isEmpty() && !rawText.startsWith("/")) {
    String cleanMsg = foldViToAscii(rawText);
    if (!cleanMsg.isEmpty() && !activeFile.isEmpty()) {
      if (getFreeStorageBytes() < 8192) {
        ensureFreeSpaceFifo(FS_SAFETY_MARGIN);
      }
      File nf = LittleFS.open(notePathForMedia(activeFile), "w");
      if (nf) { nf.print(cleanMsg); nf.close(); }
      pendingDisplayFile = activeFile;
      triggerDisplayNow = true;
      commitTelegramOffset(updId);
      remoteLastStatus = "Da nhan loi nhan: " + cleanMsg;
      isRemoteBusy = false;
      return true;
    }
  }

  commitTelegramOffset(updId);
  isRemoteBusy = false;
  return true;
}

void tickRemoteSync() {
  if (isRemoteBusy) return;
  if (!staConnected || apRunning || WiFi.status() != WL_CONNECTED) return;
  if (bootMenuState != MENU_NONE || qrMode != QR_NONE) return;

  if (triggerRemotePollNow) {
    triggerRemotePollNow = false;
    lastRemotePollAt = millis();
    checkTelegramUpdatesNow();
    return;
  }

  if (!remoteEnabled || tgBotToken.length() < 15 || !hasConfiguredChatIds(tgChatId)) return;

  uint32_t intervalMs = isAnimationPlaying() ? 30000UL : 20000UL;
  if (millis() - lastRemotePollAt >= intervalMs) {
    lastRemotePollAt = millis();
    checkTelegramUpdatesNow();
  }
}
