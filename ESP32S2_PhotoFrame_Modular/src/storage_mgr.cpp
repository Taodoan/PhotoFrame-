#include "storage_mgr.h"
#include "config.h"
#include "display_mgr.h"
#include <LittleFS.h>
#include <algorithm>

bool initStorage() {
  if (!LittleFS.begin(false)) {
    Serial.println("LittleFS mount failed!");
#if FORMAT_FS_ON_FAIL
    showStatus("Formatting FS", TFT_YELLOW);
    if (!LittleFS.begin(true)) {
      showStatus("FS Error!", TFT_RED);
      return false;
    }
#else
    showStatus("FS Error!", TFT_RED);
    return false;
#endif
  }
  return true;
}

bool isPhotoFile(const String &name) {
  return name.startsWith(PHOTO_PREFIX) &&
         (name.endsWith(".jpg") || name.endsWith(".jpeg") ||
          name.endsWith(".bmp") || name.endsWith(".pfa")) &&
         name.indexOf("..") < 0;
}

bool validatePfaFile(const char *path) {
  File f = LittleFS.open(path, "r");
  if (!f) return false;
  size_t total = f.size();
  if (total < 20 || total > MAX_UPLOAD_SIZE) {
    f.close();
    return false;
  }
  uint8_t hdr[8];
  if (f.read(hdr, 8) != 8) {
    f.close();
    return false;
  }
  if (hdr[0] != 'P' || hdr[1] != 'F' || hdr[2] != 'A' || hdr[3] != '1') {
    f.close();
    return false;
  }
  uint8_t count = hdr[4];
  if (count < 1 || count > 24) {
    f.close();
    return false;
  }

  size_t pos = 8;
  for (uint8_t i = 0; i < count; ++i) {
    if (pos + 6 > total) {
      f.close();
      return false;
    }
    f.seek(pos);
    uint8_t fhdr[6];
    if (f.read(fhdr, 6) != 6) {
      f.close();
      return false;
    }
    uint32_t fSize = (uint32_t)fhdr[2] |
                     ((uint32_t)fhdr[3] << 8) |
                     ((uint32_t)fhdr[4] << 16) |
                     ((uint32_t)fhdr[5] << 24);
    if (fSize < 64 || pos + 6 + fSize > total) {
      f.close();
      return false;
    }
    if (i == 0) {
      uint8_t sig[3];
      if (f.read(sig, 3) != 3 || sig[0] != 0xFF || sig[1] != 0xD8 || sig[2] != 0xFF) {
        f.close();
        return false;
      }
    }
    pos += 6 + fSize;
  }
  f.close();
  return true;
}

std::vector<String> listPhotos() {
  std::vector<String> files;
  File root = LittleFS.open("/");
  if (!root) return files;
  File entry = root.openNextFile();
  while (entry) {
    String name = String(entry.name());
    if (!name.startsWith("/")) name = "/" + name;
    if (isPhotoFile(name) && !entry.isDirectory()) {
      files.push_back(name);
    }
    entry.close();
    entry = root.openNextFile();
  }
  root.close();
  std::sort(files.begin(), files.end());
  return files;
}

String nextMediaFilename(const char *ext) {
  for (uint16_t i = 1; i <= 999; ++i) {
    char base[24];
    snprintf(base, sizeof(base), "/photo_%03u", i);
    String b = String(base);
    if (!LittleFS.exists(b + ".jpg") &&
        !LittleFS.exists(b + ".jpeg") &&
        !LittleFS.exists(b + ".bmp") &&
        !LittleFS.exists(b + ".pfa")) {
      return b + String(ext);
    }
  }
  return "";
}

String nextPhotoFilename() {
  return nextMediaFilename(".jpg");
}

String notePathForMedia(const String &mediaPath) {
  int dot = mediaPath.lastIndexOf('.');
  if (dot <= 0) return mediaPath + ".txt";
  return mediaPath.substring(0, dot) + ".txt";
}

void removeMediaAndNote(const String &mediaPath) {
  LittleFS.remove(mediaPath);
  String note = notePathForMedia(mediaPath);
  if (LittleFS.exists(note)) {
    LittleFS.remove(note);
  }
}

String jsonEscape(const String &s) {
  String out = "";
  for (size_t i = 0; i < s.length(); ++i) {
    char c = s[i];
    if (c == '"' || c == '\\') out += '\\';
    else if (c == '\n') { out += "\\n"; continue; }
    else if (c == '\r') continue;
    out += c;
  }
  return out;
}
