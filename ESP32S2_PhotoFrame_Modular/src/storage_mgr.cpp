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
    showStatus(tr("Dang dinh dang FS", "Formatting FS"), TFT_YELLOW);
    if (!LittleFS.begin(true)) {
      showStatus(tr("Loi bo nho FS!", "FS Error!"), TFT_RED);
      return false;
    }
#else
    showStatus(tr("Loi bo nho FS!", "FS Error!"), TFT_RED);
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

std::vector<PhotoMeta> listPhotosWithSize() {
  std::vector<PhotoMeta> items;
  File root = LittleFS.open("/");
  if (!root) return items;
  File entry = root.openNextFile();
  while (entry) {
    String name = String(entry.name());
    if (!name.startsWith("/")) name = "/" + name;
    if (isPhotoFile(name) && !entry.isDirectory()) {
      items.push_back({name, entry.size()});
    }
    entry.close();
    entry = root.openNextFile();
  }
  root.close();
  std::sort(items.begin(), items.end(), [](const PhotoMeta &a, const PhotoMeta &b) {
    uint32_t ia = extractPhotoIndex(a.name);
    uint32_t ib = extractPhotoIndex(b.name);
    if (ia != ib) return ia < ib;
    return a.name < b.name;
  });
  return items;
}

std::vector<String> listPhotos() {
  std::vector<PhotoMeta> items = listPhotosWithSize();
  std::vector<String> files;
  files.reserve(items.size());
  for (size_t i = 0; i < items.size(); ++i) {
    files.push_back(items[i].name);
  }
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
    prunePhotoFromAlbums(victim);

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
  String out;
  out.reserve(s.length() + 4);
  for (size_t i = 0; i < s.length(); ++i) {
    unsigned char c = (unsigned char)s[i];
    if (c == '"' || c == '\\') { out += '\\'; out += (char)c; }
    else if (c == '\n') out += "\\n";
    else if (c == '\r') out += "\\r";
    else if (c == '\t') out += "\\t";
    else if (c == '\b') out += "\\b";
    else if (c == '\f') out += "\\f";
    else if (c >= 0x20) out += (char)c;
  }
  return out;
}

// ---------------- ALBUMS / COLLECTIONS (/albums.json, zero photo duplication) ----------------
static const char *ALBUMS_PATH = "/albums.json";
static const char *ALBUMS_TMP_PATH = "/albums.tmp";

static String trimUtf8(const String &s, size_t maxBytes) {
  String t = s;
  t.trim();
  if (t.length() <= maxBytes) return t;
  size_t cut = maxBytes;
  while (cut > 0 && ((uint8_t)t[cut] & 0xC0) == 0x80) {
    --cut;
  }
  return t.substring(0, cut);
}

static String sanitizeAlbumId(const String &raw) {
  String out;
  for (size_t i = 0; i < raw.length() && out.length() < 32; ++i) {
    char c = raw[i];
    if ((c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') ||
        (c >= '0' && c <= '9') || c == '_' || c == '-') {
      out += c;
    }
  }
  return out;
}

struct JsonCursor {
  const char *p;
  const char *end;

  void skipWs() {
    while (p < end && (*p == ' ' || *p == '\t' || *p == '\r' || *p == '\n')) ++p;
  }
  bool eat(char c) {
    skipWs();
    if (p < end && *p == c) { ++p; return true; }
    return false;
  }
  bool parseString(String &out) {
    skipWs();
    if (p >= end || *p != '"') return false;
    ++p;
    out = "";
    while (p < end) {
      char c = *p++;
      if (c == '"') return true;
      if (c == '\\') {
        if (p >= end) return false;
        char e = *p++;
        if (e == '"' || e == '\\' || e == '/') out += e;
        else if (e == 'n') out += '\n';
        else if (e == 'r') out += '\r';
        else if (e == 't') out += '\t';
        else if (e == 'b') out += '\b';
        else if (e == 'f') out += '\f';
        else if (e == 'u' && p + 4 <= end) {
          uint32_t code = 0;
          for (int k = 0; k < 4; ++k) {
            char h = p[k];
            code <<= 4;
            if (h >= '0' && h <= '9') code |= (uint32_t)(h - '0');
            else if (h >= 'a' && h <= 'f') code |= (uint32_t)(h - 'a' + 10);
            else if (h >= 'A' && h <= 'F') code |= (uint32_t)(h - 'A' + 10);
            else return false;
          }
          p += 4;
          if (code < 0x80) out += (char)code;
          else if (code < 0x800) {
            out += (char)(0xC0 | (code >> 6));
            out += (char)(0x80 | (code & 0x3F));
          } else {
            out += (char)(0xE0 | (code >> 12));
            out += (char)(0x80 | ((code >> 6) & 0x3F));
            out += (char)(0x80 | (code & 0x3F));
          }
        } else {
          return false;
        }
      } else {
        out += c;
      }
      if (out.length() > 160) return false;
    }
    return false;
  }
  bool parseInt(long &out) {
    skipWs();
    bool neg = false;
    if (p < end && *p == '-') { neg = true; ++p; }
    if (p >= end || *p < '0' || *p > '9') return false;
    long v = 0;
    while (p < end && *p >= '0' && *p <= '9') {
      if (v < 1000000L) v = v * 10 + (*p - '0');
      ++p;
    }
    out = neg ? -v : v;
    return true;
  }
  bool parseBool(bool &out) {
    skipWs();
    if (end - p >= 4 && memcmp(p, "true", 4) == 0) { p += 4; out = true; return true; }
    if (end - p >= 5 && memcmp(p, "false", 5) == 0) { p += 5; out = false; return true; }
    return false;
  }
  bool skipValue(int depth = 0) {
    if (depth > 8) return false;
    skipWs();
    if (p >= end) return false;
    if (*p == '"') {
      ++p;
      while (p < end) {
        char c = *p++;
        if (c == '\\') { if (p >= end) return false; ++p; }
        else if (c == '"') return true;
      }
      return false;
    }
    if (*p == '{') {
      ++p;
      if (eat('}')) return true;
      String k;
      while (true) {
        if (!parseString(k) || !eat(':') || !skipValue(depth + 1)) return false;
        if (eat('}')) return true;
        if (!eat(',')) return false;
      }
    }
    if (*p == '[') {
      ++p;
      if (eat(']')) return true;
      while (true) {
        if (!skipValue(depth + 1)) return false;
        if (eat(']')) return true;
        if (!eat(',')) return false;
      }
    }
    while (p < end && *p != ',' && *p != '}' && *p != ']' && *p != ' ' && *p != '\t' && *p != '\r' && *p != '\n') ++p;
    return true;
  }
};

static bool hasPhotoInVec(const std::vector<String> &vec, const String &path) {
  for (size_t i = 0; i < vec.size(); ++i) {
    if (vec[i] == path) return true;
  }
  return false;
}

static bool hasAlbumIdInVec(const std::vector<AlbumEntry> &albums, const String &id) {
  for (size_t i = 0; i < albums.size(); ++i) {
    if (albums[i].id == id) return true;
  }
  return false;
}

bool parseAlbumsJson(
    const String &raw,
    std::vector<AlbumEntry> &outAlbums,
    bool &outHasActiveId,
    String &outActiveId) {
  outAlbums.clear();
  outHasActiveId = false;
  outActiveId = "";
  if (raw.isEmpty() || raw.length() > MAX_ALBUMS_JSON) return false;

  JsonCursor jc = {raw.c_str(), raw.c_str() + raw.length()};
  if (!jc.eat('{')) return false;
  if (jc.eat('}')) {
    jc.skipWs();
    return jc.p == jc.end;
  }

  String key;
  while (true) {
    if (!jc.parseString(key) || !jc.eat(':')) return false;
    if (key == "activeAlbumId") {
      String val;
      if (!jc.parseString(val)) return false;
      outHasActiveId = true;
      outActiveId = sanitizeAlbumId(val);
    } else if (key == "albums") {
      if (!jc.eat('[')) return false;
      if (!jc.eat(']')) {
        while (true) {
          if (!jc.eat('{')) return false;
          AlbumEntry a;
          a.slideSec = 5;
          a.random = false;
          if (!jc.eat('}')) {
            String ak;
            while (true) {
              if (!jc.parseString(ak) || !jc.eat(':')) return false;
              if (ak == "id") {
                String v;
                if (!jc.parseString(v)) return false;
                a.id = sanitizeAlbumId(v);
              } else if (ak == "name") {
                String v;
                if (!jc.parseString(v)) return false;
                a.name = trimUtf8(v, 48);
              } else if (ak == "slideSec") {
                long v = 5;
                if (!jc.parseInt(v)) return false;
                a.slideSec = (uint16_t)constrain(v, 3L, 600L);
              } else if (ak == "random") {
                bool v = false;
                if (!jc.parseBool(v)) return false;
                a.random = v;
              } else if (ak == "photos") {
                if (!jc.eat('[')) return false;
                if (!jc.eat(']')) {
                  while (true) {
                    String ph;
                    if (!jc.parseString(ph)) return false;
                    ph.trim();
                    if (!ph.isEmpty() && !ph.startsWith("/")) ph = "/" + ph;
                    if (a.photos.size() < MAX_PHOTOS_PER_ALBUM &&
                        isPhotoFile(ph) && LittleFS.exists(ph) &&
                        !hasPhotoInVec(a.photos, ph)) {
                      a.photos.push_back(ph);
                    }
                    if (jc.eat(']')) break;
                    if (!jc.eat(',')) return false;
                  }
                }
              } else {
                if (!jc.skipValue(2)) return false;
              }
              if (jc.eat('}')) break;
              if (!jc.eat(',')) return false;
            }
          }
          if (!a.id.isEmpty() && outAlbums.size() < MAX_ALBUMS && !hasAlbumIdInVec(outAlbums, a.id)) {
            if (a.name.isEmpty()) a.name = a.id;
            outAlbums.push_back(a);
          }
          if (jc.eat(']')) break;
          if (!jc.eat(',')) return false;
        }
      }
    } else {
      if (!jc.skipValue(1)) return false;
    }
    if (jc.eat('}')) break;
    if (!jc.eat(',')) return false;
  }
  jc.skipWs();
  return jc.p == jc.end;
}

String serializeAlbumsJson(const String &curActiveId, const std::vector<AlbumEntry> &albums) {
  String effectiveActive = hasAlbumIdInVec(albums, curActiveId) ? curActiveId : String("");
  String out;
  out.reserve(128 + albums.size() * 96);
  out += "{\"activeAlbumId\":\"";
  out += jsonEscape(effectiveActive);
  out += "\",\"albums\":[";
  for (size_t i = 0; i < albums.size(); ++i) {
    if (i > 0) out += ",";
    const AlbumEntry &a = albums[i];
    out += "{\"id\":\"";
    out += jsonEscape(a.id);
    out += "\",\"name\":\"";
    out += jsonEscape(a.name);
    out += "\",\"photos\":[";
    for (size_t j = 0; j < a.photos.size(); ++j) {
      if (j > 0) out += ",";
      out += "\"";
      out += jsonEscape(a.photos[j]);
      out += "\"";
    }
    out += "],\"slideSec\":";
    out += String(a.slideSec);
    out += ",\"random\":";
    out += a.random ? "true" : "false";
    out += "}";
  }
  out += "]}";
  return out;
}

bool loadAlbums(std::vector<AlbumEntry> &outAlbums, String &outStoredActiveId) {
  outAlbums.clear();
  outStoredActiveId = "";
  if (!LittleFS.exists(ALBUMS_PATH)) return false;
  File f = LittleFS.open(ALBUMS_PATH, "r");
  if (!f) return false;
  size_t sz = f.size();
  if (sz == 0 || sz > MAX_ALBUMS_JSON) {
    f.close();
    return false;
  }
  String raw;
  raw.reserve(sz + 4);
  while (f.available()) {
    raw += (char)f.read();
    if (raw.length() > MAX_ALBUMS_JSON) { f.close(); return false; }
  }
  f.close();
  bool hasAct = false;
  return parseAlbumsJson(raw, outAlbums, hasAct, outStoredActiveId);
}

bool writeAlbumsAtomic(const String &canonicalJson) {
  if (canonicalJson.length() > MAX_ALBUMS_JSON) return false;
  if (getFreeStorageBytes() < canonicalJson.length() + 4096) return false;
  LittleFS.remove(ALBUMS_TMP_PATH);
  File f = LittleFS.open(ALBUMS_TMP_PATH, "w");
  if (!f) return false;
  size_t written = f.write((const uint8_t *)canonicalJson.c_str(), canonicalJson.length());
  f.close();
  if (written != canonicalJson.length()) {
    LittleFS.remove(ALBUMS_TMP_PATH);
    return false;
  }
  if (!LittleFS.rename(ALBUMS_TMP_PATH, ALBUMS_PATH)) {
    LittleFS.remove(ALBUMS_PATH);
    if (!LittleFS.rename(ALBUMS_TMP_PATH, ALBUMS_PATH)) {
      LittleFS.remove(ALBUMS_TMP_PATH);
      return false;
    }
  }
  return true;
}

std::vector<String> getAlbumPhotosById(const String &albumId, bool *outFound) {
  if (outFound) *outFound = false;
  std::vector<String> result;
  if (albumId.isEmpty()) return result;
  std::vector<AlbumEntry> albums;
  String stored;
  if (!loadAlbums(albums, stored)) return result;
  for (size_t i = 0; i < albums.size(); ++i) {
    if (albums[i].id == albumId) {
      if (outFound) *outFound = true;
      return albums[i].photos;
    }
  }
  return result;
}

std::vector<String> getSlideshowPhotoPool() {
  if (!activeAlbumId.isEmpty()) {
    bool found = false;
    std::vector<String> pool = getAlbumPhotosById(activeAlbumId, &found);
    if (found && pool.size() >= 2) {
      return pool;
    }
  }
  return listPhotos();
}

bool prunePhotoFromAlbums(const String &photoPath) {
  if (photoPath.isEmpty() || !LittleFS.exists(ALBUMS_PATH)) return false;
  std::vector<AlbumEntry> albums;
  String stored;
  if (!loadAlbums(albums, stored)) return false;
  bool changed = false;
  for (size_t i = 0; i < albums.size(); ++i) {
    auto &ph = albums[i].photos;
    for (size_t j = 0; j < ph.size(); ) {
      if (ph[j] == photoPath) {
        ph.erase(ph.begin() + j);
        changed = true;
      } else {
        ++j;
      }
    }
  }
  if (!changed) return false;
  String canon = serializeAlbumsJson(activeAlbumId, albums);
  return writeAlbumsAtomic(canon);
}
