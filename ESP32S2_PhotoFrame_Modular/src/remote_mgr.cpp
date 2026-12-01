#include "remote_mgr.h"
#include "config.h"
#include "app_state.h"
#include "storage_mgr.h"
#include "display_mgr.h"
#include <WiFi.h>
#include <WiFiClientSecure.h>
#include <LittleFS.h>

static uint32_t lastRemotePollAt = 0;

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
    {"Ú","U"},{"Ù","U"},{"Ủ","U"},{"Ũ","U"},{"Ụ","U"},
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

static bool httpsGetText(const String &path, String &outBody, size_t maxBytes = 6144) {
  WiFiClientSecure client;
  client.setInsecure();
  client.setTimeout(5);
  if (!client.connect("api.telegram.org", 443)) {
    return false;
  }
  client.print(String("GET ") + path + " HTTP/1.0\r\nHost: api.telegram.org\r\nConnection: close\r\n\r\n");

  uint32_t t0 = millis();
  bool headerDone = false;
  String line = "";
  int statusCode = 0;

  while ((client.connected() || client.available()) && (millis() - t0 < 6000)) {
    if (!client.available()) {
      delay(5);
      continue;
    }
    if (!headerDone) {
      line = client.readStringUntil('\n');
      if (statusCode == 0 && line.startsWith("HTTP/")) {
        statusCode = line.substring(9, 12).toInt();
      }
      if (line == "\r" || line.length() == 0) {
        headerDone = true;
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
  }
  client.stop();
  return statusCode == 200;
}

static bool httpsDownloadToTemp(const String &path, size_t &outWritten, uint8_t first4[4], uint8_t last2[2]) {
  outWritten = 0;
  WiFiClientSecure client;
  client.setInsecure();
  client.setTimeout(8);
  if (!client.connect("api.telegram.org", 443)) {
    return false;
  }
  client.print(String("GET ") + path + " HTTP/1.0\r\nHost: api.telegram.org\r\nConnection: close\r\n\r\n");

  int statusCode = 0;
  bool headerDone = false;
  uint32_t t0 = millis();
  while ((client.connected() || client.available()) && !headerDone && (millis() - t0 < 6000)) {
    if (!client.available()) {
      delay(5);
      continue;
    }
    String line = client.readStringUntil('\n');
    if (statusCode == 0 && line.startsWith("HTTP/")) {
      statusCode = line.substring(9, 12).toInt();
    }
    if (line == "\r" || line.length() == 0) {
      headerDone = true;
    }
  }
  if (statusCode != 200) {
    client.stop();
    return false;
  }

  LittleFS.remove("/upload.tmp");
  File f = LittleFS.open("/upload.tmp", "w");
  if (!f) {
    client.stop();
    return false;
  }

  uint8_t buf[1024];
  while ((client.connected() || client.available()) && (millis() - t0 < 14000)) {
    int avail = client.available();
    if (avail <= 0) {
      delay(5);
      continue;
    }
    int toRead = avail > (int)sizeof(buf) ? (int)sizeof(buf) : avail;
    int n = client.read(buf, toRead);
    if (n <= 0) continue;

    if (outWritten + (size_t)n > MAX_UPLOAD_SIZE) {
      f.close();
      LittleFS.remove("/upload.tmp");
      client.stop();
      return false;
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
      return false;
    }
    outWritten += (size_t)n;
  }

  f.close();
  client.stop();
  return outWritten >= 64;
}

static String pickBestTelegramPhotoId(const String &json) {
  int pArr = json.indexOf("\"photo\":[");
  if (pArr < 0) return "";
  int endArr = json.indexOf("]", pArr);
  if (endArr < 0) endArr = json.length();

  String bestId = "";
  int bestW = 0;
  int cur = pArr;
  while (cur < endArr) {
    int fPos = json.indexOf("\"file_id\":\"", cur);
    if (fPos < 0 || fPos >= endArr) break;
    String fid = extractJsonString(json, "file_id", fPos - 2);
    int w = (int)extractJsonInt64(json, "width", fPos);
    int fsize = (int)extractJsonInt64(json, "file_size", fPos);
    if (fsize <= MAX_UPLOAD_SIZE && !fid.isEmpty()) {
      // Ưu tiên ảnh cỡ <= 320px của Telegram để sắc nét vừa khít màn 240x240 mà tải cực nhanh
      if (bestId.isEmpty() || (w <= 320 && w >= bestW)) {
        bestId = fid;
        bestW = w;
      }
    }
    cur = fPos + 12;
  }
  return bestId;
}

bool checkTelegramUpdatesNow() {
  if (tgBotToken.length() < 15 || WiFi.status() != WL_CONNECTED || apRunning) {
    return false;
  }
  if (LittleFS.totalBytes() - LittleFS.usedBytes() < 40000) {
    remoteLastStatus = "Bo nho Flash day";
    return false;
  }

  String url = "/bot" + tgBotToken + "/getUpdates?limit=1&timeout=0";
  if (tgUpdateOffset > 0) {
    url += "&offset=" + String((long long)tgUpdateOffset);
  }

  String body = "";
  if (!httpsGetText(url, body, 6144)) {
    remoteLastStatus = "Loi ket noi Telegram";
    return false;
  }

  int updIdx = body.indexOf("\"update_id\":");
  if (updIdx < 0) {
    remoteLastStatus = "Da dong bo (Khong co tin moi)";
    return true;
  }

  int64_t updId = extractJsonInt64(body, "update_id", updIdx - 2);
  if (updId > 0) {
    tgUpdateOffset = updId + 1;
    prefs.putLong64("tg_offset", tgUpdateOffset);
  }

  int chatIdx = body.indexOf("\"chat\":{");
  int64_t msgChatId = (chatIdx >= 0) ? extractJsonInt64(body, "id", chatIdx) : 0;
  if (!tgChatId.isEmpty() && String((long long)msgChatId) != tgChatId) {
    remoteLastStatus = "Bo qua tin tu Chat ID la";
    return true;
  }

  // 1. Kiểm tra file đính kèm (.jpg / .pfa gửi chuẩn từ App) hoặc ảnh nén từ chat Telegram
  String fileId = "";
  int docIdx = body.indexOf("\"document\":{");
  if (docIdx >= 0) {
    int64_t docSize = extractJsonInt64(body, "file_size", docIdx);
    if (docSize <= MAX_UPLOAD_SIZE) {
      fileId = extractJsonString(body, "file_id", docIdx);
    }
  }
  if (fileId.isEmpty()) {
    fileId = pickBestTelegramPhotoId(body);
  }

  String rawCaption = extractJsonString(body, "caption");
  if (rawCaption == "#pf") rawCaption = ""; // Ảnh từ App đã nhúng chữ trực tiếp lên ảnh
  String asciiCaption = foldViToAscii(rawCaption);

  if (!fileId.isEmpty()) {
    String infoBody = "";
    if (!httpsGetText("/bot" + tgBotToken + "/getFile?file_id=" + fileId, infoBody, 2048)) {
      remoteLastStatus = "Loi lay duong dan file";
      return false;
    }
    String filePath = extractJsonString(infoBody, "file_path");
    if (filePath.isEmpty()) {
      remoteLastStatus = "Khong tim thay file_path";
      return false;
    }

    size_t written = 0;
    uint8_t first4[4] = {0, 0, 0, 0};
    uint8_t last2[2] = {0, 0};
    if (!httpsDownloadToTemp("/file/bot" + tgBotToken + "/" + filePath, written, first4, last2)) {
      remoteLastStatus = "Tai file tu xa that bai";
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
        remoteLastStatus = "Da nhan anh dong: " + dest.substring(1);
        return true;
      }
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
        remoteLastStatus = "Da nhan anh moi: " + dest.substring(1);
        return true;
      }
    }
    LittleFS.remove("/upload.tmp");
    remoteLastStatus = "Dinh dang file tu xa khong hop le";
    return false;
  }

  // 2. Nếu chỉ gửi tin nhắn chữ (lời nhắn từ xa) -> gắn lời nhắn lên bức ảnh đang chiếu
  String rawText = extractJsonString(body, "text");
  if (!rawText.isEmpty() && !rawText.startsWith("/")) {
    String cleanMsg = foldViToAscii(rawText);
    if (!cleanMsg.isEmpty() && !activeFile.isEmpty()) {
      File nf = LittleFS.open(notePathForMedia(activeFile), "w");
      if (nf) { nf.print(cleanMsg); nf.close(); }
      pendingDisplayFile = activeFile;
      triggerDisplayNow = true;
      remoteLastStatus = "Da nhan loi nhan: " + cleanMsg;
      return true;
    }
  }

  return true;
}

void tickRemoteSync() {
  if (!staConnected || apRunning || WiFi.status() != WL_CONNECTED) return;
  if (bootMenuState != MENU_NONE || qrMode != QR_NONE) return;

  if (triggerRemotePollNow) {
    triggerRemotePollNow = false;
    lastRemotePollAt = millis();
    checkTelegramUpdatesNow();
    return;
  }

  if (!remoteEnabled || tgBotToken.length() < 15) return;

  uint32_t intervalMs = isAnimationPlaying() ? 30000UL : 20000UL;
  if (millis() - lastRemotePollAt >= intervalMs) {
    lastRemotePollAt = millis();
    checkTelegramUpdatesNow();
  }
}
