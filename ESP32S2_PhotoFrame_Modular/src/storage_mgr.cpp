#include "storage_mgr.h"
#include "config.h"
#include "app_state.h"
#include "display_mgr.h"
#include <LittleFS.h>
#include <algorithm>

static uint32_t extractPhotoIndex(const String &name) {
  const size_t prefixLen = strlen(PHOTO_PREFIX);
  if (!name.startsWith(PHOTO_PREFIX)) return 0;
  uint32_t val = 0;
  for (size_t i = prefixLen; i < name.length(); ++i) {
    char c = name[i];
    if (c >= '0' && c <= '9') {
      val = val * 10U + (uint32_t)(c - '0');
    } else {
      break;
    }
  }
  return val;
}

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
  std::sort(files.begin(), files.end(), [](const String &a, const String &b) {
    uint32_t ia = extractPhotoIndex(a);
    uint32_t ib = extractPhotoIndex(b);
    if (ia != ib) return ia < ib;
    return a < b;
  });
  return files;
}

String nextMediaFilename(const char *ext) {
  std::vector<String> existing = listPhotos();
  uint32_t maxIdx = 0;
  for (size_t i = 0; i < existing.size(); ++i) {
    uint32_t idx = extractPhotoIndex(existing[i]);
    if (idx > maxIdx) maxIdx = idx;
  }
  uint32_t seq = prefs.getUInt("media_seq", 0);
  if (seq < maxIdx) seq = maxIdx;

  for (uint32_t step = 0; step < 2000; ++step) {
    ++seq;
    if (seq > 999999UL) seq = 1;
    char base[28];
    snprintf(base, sizeof(base), "/photo_%03lu", (unsigned long)seq);
    String b = String(base);
    if (!LittleFS.exists(b + ".jpg") &&
        !LittleFS.exists(b + ".jpeg") &&
        !LittleFS.exists(b + ".bmp") &&
        !LittleFS.exists(b + ".pfa")) {
      prefs.putUInt("media_seq", seq);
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
  stopAnimationIfPath(mediaPath);
  LittleFS.remove(mediaPath);
  String note = notePathForMedia(mediaPath);
  if (LittleFS.exists(note)) {
    LittleFS.remove(note);
  }
}

size_t getFreeStorageBytes() {
  size_t total = LittleFS.totalBytes();
  size_t used = LittleFS.usedBytes();
  return (total > used) ? (total - used) : 0;
}

bool ensureFreeSpaceFifo(size_t requiredBytes) {
  while (getFreeStorageBytes() < requiredBytes) {
    std::vector<String> photos = listPhotos();
    if (photos.empty()) break;

    // Ưu tiên xóa ảnh cũ nhất không đang hiển thị (tránh màn hình trống nếu mạng đứt giữa chừng)
    String victim = photos[0];
    if (victim == activeFile && photos.size() >= 2) {
      victim = photos[1];
    }

    Serial.printf("[FIFO] Bo nho day -> tu dong xoa anh cu nhat: %s\n", victim.c_str());
    removeMediaAndNote(victim);

    if (victim == activeFile) {
      activeFile = "";
      prefs.putString("active", activeFile);
    }
    if (photos.size() - 1 < 2 && slideshowEnabled) {
      slideshowEnabled = false;
      prefs.putBool("slide", false);
    }
  }
  return getFreeStorageBytes() >= requiredBytes;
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
