#include <LittleFS.h>
#include "display_mgr.h"
#include "storage_mgr.h"
#include "app_state.h"
#include "wifi_mgr.h"
#include "power_mgr.h"
#include <WiFi.h>
#include <math.h>
#include <time.h>
#include <vector>

LGFX tft;

struct AnimFrameDesc {
  uint32_t offset;
  uint32_t size;
  uint16_t delayMs;
};

static File animFile;
static String animActivePath = "";
static AnimFrameDesc animFrames[24];
static uint8_t animFrameCount = 0;
static uint8_t animCurIndex = 0;
static uint32_t animLastTick = 0;
static String animCaption = "";
static std::vector<uint8_t> animFrameBuf;

void releaseAnimationBuffer() {
  animFrameBuf.clear();
  animFrameBuf.shrink_to_fit();
}

void stopAnimationPlayback() {
  if (animFile) {
    animFile.close();
  }
  animActivePath = "";
  animFrameCount = 0;
  animCurIndex = 0;
  animCaption = "";
  releaseAnimationBuffer();
}

void stopAnimationIfPath(const String &path) {
  if (!path.isEmpty() && animActivePath == path) {
    stopAnimationPlayback();
  }
}

static void stopAnimationState() {
  stopAnimationPlayback();
}

static String readMediaNote(const String &mediaPath) {
  String np = notePathForMedia(mediaPath);
  if (!LittleFS.exists(np)) return "";
  File nf = LittleFS.open(np, "r");
  if (!nf) return "";
  String s = nf.readString();
  nf.close();
  s.trim();
  return s;
}

void drawCaptionBanner(const String &text) {
  if (text.isEmpty()) return;
  String line = text;
  if (line.length() > 32) {
    line = line.substring(0, 30) + "..";
  }
  tft.startWrite();
  tft.fillRoundRect(6, 208, 228, 26, 7, TFT_BLACK);
  tft.drawRoundRect(6, 208, 228, 26, 7, TFT_CYAN);
  tft.setFont(&fonts::Font2);
  tft.setTextSize(1);
  tft.setTextDatum(MC_DATUM);
  tft.setTextColor(TFT_WHITE);
  tft.drawString(line, 120, 221);
  tft.endWrite();
}

static bool drawSinglePfaFrame(File &f, const AnimFrameDesc &desc) {
  if (desc.size < 64 || desc.size > 90000) return false;
  if (animFrameBuf.size() < desc.size) {
    animFrameBuf.resize(desc.size);
  }
  if (!f.seek(desc.offset)) return false;
  if (f.read(animFrameBuf.data(), desc.size) != desc.size) return false;
  bool ok = tft.drawJpg(animFrameBuf.data(), desc.size, 0, 0);
  if (ok) {
    if (!animCaption.isEmpty()) {
      drawCaptionBanner(animCaption);
    }
    if (batteryOverlayUntil > 0 && (int32_t)(batteryOverlayUntil - millis()) > 0) {
      drawBatteryOverlayBadge();
    } else {
      drawCornerClockBadge();
    }
  }
  return ok;
}

static bool loadAndStartPfa(const String &path) {
  stopAnimationState();
  animFile = LittleFS.open(path, "r");
  if (!animFile) return false;
  size_t total = animFile.size();
  uint8_t hdr[8];
  if (total < 20 || animFile.read(hdr, 8) != 8) {
    stopAnimationState();
    return false;
  }
  if (hdr[0] != 'P' || hdr[1] != 'F' || hdr[2] != 'A' || hdr[3] != '1') {
    stopAnimationState();
    return false;
  }
  uint8_t count = hdr[4];
  uint16_t defDelay = (uint16_t)hdr[5] | ((uint16_t)hdr[6] << 8);
  if (defDelay < 50) defDelay = 100;
  if (count < 1 || count > 24) {
    stopAnimationState();
    return false;
  }

  size_t pos = 8;
  for (uint8_t i = 0; i < count; ++i) {
    if (pos + 6 > total) {
      stopAnimationState();
      return false;
    }
    animFile.seek(pos);
    uint8_t fhdr[6];
    if (animFile.read(fhdr, 6) != 6) {
      stopAnimationState();
      return false;
    }
    uint16_t dMs = (uint16_t)fhdr[0] | ((uint16_t)fhdr[1] << 8);
    if (dMs < 50) dMs = defDelay;
    if (dMs > 3000) dMs = 3000;
    uint32_t fSize = (uint32_t)fhdr[2] |
                     ((uint32_t)fhdr[3] << 8) |
                     ((uint32_t)fhdr[4] << 16) |
                     ((uint32_t)fhdr[5] << 24);
    if (fSize < 64 || pos + 6 + fSize > total) {
      stopAnimationState();
      return false;
    }
    animFrames[i].offset = pos + 6;
    animFrames[i].size = fSize;
    animFrames[i].delayMs = dMs;
    pos += 6 + fSize;
  }

  animCaption = readMediaNote(path);
  bool ok = drawSinglePfaFrame(animFile, animFrames[0]);
  if (!ok) {
    stopAnimationState();
    return false;
  }
  if (count < 2) {
    // Ảnh PFA chỉ có 1 frame thì không cần giữ mở file nữa
    animFile.close();
  }
  animActivePath = path;
  animFrameCount = count;
  animCurIndex = 0;
  animLastTick = millis();
  return true;
}

bool isAnimationPlaying() {
  return animFrameCount >= 2 && !animActivePath.isEmpty();
}

void tickAnimation() {
  if (animFrameCount < 2 || animActivePath.isEmpty()) return;
  if (isNightDimActive && nightBrightPct == 0) return;
  uint32_t now = millis();
  if (now - animLastTick < animFrames[animCurIndex].delayMs) return;

  animLastTick = now;
  animCurIndex = (animCurIndex + 1) % animFrameCount;
  if (!animFile) {
    animFile = LittleFS.open(animActivePath, "r");
    if (!animFile) {
      stopAnimationState();
      return;
    }
  }
  if (!drawSinglePfaFrame(animFile, animFrames[animCurIndex])) {
    stopAnimationState();
  }
}

uint8_t getEffectiveBrightness() {
  if (qrMode != QR_NONE || bootMenuState != MENU_NONE) {
    return currentBrightness < 40 ? 40 : currentBrightness;
  }
  if (isNightDimActive) {
    return nightBrightPct;
  }
  return currentBrightness;
}

void refreshBacklightNow() {
#if TFT_BL_PIN >= 0
  tft.setBrightness(brightnessToPwm(getEffectiveBrightness()));
#endif
}

bool evaluateNightModeNow() {
  bool wantNight = false;
  if (nightModeEnabled) {
    uint8_t hh = 0, mm = 0;
    if (getSyncedTimeHm(hh, mm)) {
      uint16_t curMin = (uint16_t)hh * 60U + mm;
      if (nightStartMin < nightEndMin) {
        wantNight = (curMin >= nightStartMin && curMin < nightEndMin);
      } else if (nightStartMin > nightEndMin) {
        wantNight = (curMin >= nightStartMin || curMin < nightEndMin);
      }
    }
  }
  bool changed = (wantNight != isNightDimActive);
  isNightDimActive = wantNight;
  return changed;
}

void applyDisplayRotation(uint8_t rotIndex, bool redrawCurrent) {
  displayRotation = rotIndex % 4;
  tft.setRotation(displayRotation);
  if (redrawCurrent && bootMenuState == MENU_NONE && qrMode == QR_NONE) {
    if (!activeFile.isEmpty() && LittleFS.exists(activeFile)) {
      renderPhoto(activeFile, false, false);
    } else {
      showStatus("Frame Ready", TFT_GREEN);
    }
  }
}

bool getSyncedTimeHm(uint8_t &outHour, uint8_t &outMin) {
  time_t now = time(nullptr);
  if (now < 1700000000) return false;
  struct tm ti;
  localtime_r(&now, &ti);
  outHour = (uint8_t)ti.tm_hour;
  outMin = (uint8_t)ti.tm_min;
  return true;
}

void drawCornerClockBadge() {
  if (!clockOverlayEnabled) return;
  uint8_t hh = 0, mm = 0;
  if (!getSyncedTimeHm(hh, mm)) return;
  char buf[8];
  snprintf(buf, sizeof(buf), "%02u:%02u", (unsigned)hh, (unsigned)mm);

  tft.startWrite();
  tft.fillRoundRect(184, 6, 50, 18, 5, TFT_BLACK);
  tft.drawRoundRect(184, 6, 50, 18, 5, 0x39E7);
  tft.setFont(&fonts::Font2);
  tft.setTextSize(1);
  tft.setTextDatum(MC_DATUM);
  tft.setTextColor(TFT_WHITE);
  tft.drawString(buf, 209, 15);
  tft.endWrite();
}

static BatteryStatus cachedBatPopup = {0, 0, false};

void drawBatteryOverlayBadge() {
  uint32_t accent = TFT_CYAN;
  char label[32];
  if (cachedBatPopup.connected) {
    if (cachedBatPopup.percent >= 50) {
      accent = TFT_GREEN;
    } else if (cachedBatPopup.percent >= 20) {
      accent = TFT_YELLOW;
    } else {
      accent = TFT_RED;
    }
    snprintf(label, sizeof(label), "Pin: %u%% (%.2fV)",
             (unsigned)cachedBatPopup.percent,
             cachedBatPopup.milliVolts / 1000.0f);
  } else {
    snprintf(label, sizeof(label), "Pin: Chua gan (GPIO%d)", BAT_ADC_PIN);
  }

  tft.startWrite();
  tft.fillRoundRect(16, 8, 208, 30, 8, TFT_BLACK);
  tft.drawRoundRect(16, 8, 208, 30, 8, accent);

  // Vẽ biểu tượng viên pin nhỏ bên trái
  const int bx = 26, by = 16, bw = 24, bh = 13;
  tft.drawRoundRect(bx, by, bw, bh, 2, TFT_WHITE);
  tft.fillRect(bx + bw, by + 3, 3, 7, TFT_WHITE);
  if (cachedBatPopup.connected && cachedBatPopup.percent > 0) {
    int fw = ((bw - 4) * cachedBatPopup.percent) / 100;
    if (fw < 2) fw = 2;
    tft.fillRect(bx + 2, by + 2, fw, bh - 4, accent);
  }

  tft.setFont(&fonts::Font2);
  tft.setTextSize(1);
  tft.setTextDatum(ML_DATUM);
  tft.setTextColor(TFT_WHITE);
  tft.drawString(label, bx + bw + 10, 23);
  tft.endWrite();
}

void showBatteryPopup5s() {
  refreshBacklightNow();
#if TFT_BL_PIN >= 0
  if (isNightDimActive && nightBrightPct < 25) {
    tft.setBrightness(brightnessToPwm(35));
  }
#endif
  cachedBatPopup = getCachedBatteryStatus(true);
  batteryOverlayUntil = millis() + BAT_OVERLAY_MS;
  drawBatteryOverlayBadge();
}

void drawOtaProgressScreen(uint8_t pct, const char *subMsg) {
  if (pct > 100) pct = 100;
  static bool headerDrawn = false;
  if (pct == 0 || !headerDrawn) {
    stopAnimationState();
    tft.fillScreen(TFT_BLACK);
#if TFT_BL_PIN >= 0
    tft.setBrightness(brightnessToPwm(currentBrightness < 45 ? 45 : currentBrightness));
#endif
    tft.setFont(&fonts::Font2);
    tft.setTextSize(1);
    tft.setTextDatum(TC_DATUM);
    tft.setTextColor(TFT_CYAN);
    tft.drawString("OTA Firmware Update", 120, 48);
    headerDrawn = true;
  }

  tft.startWrite();
  tft.fillRect(10, 92, 220, 26, TFT_BLACK);
  tft.setFont(&fonts::Font2);
  tft.setTextSize(1);
  tft.setTextDatum(MC_DATUM);
  tft.setTextColor(TFT_WHITE);
  tft.drawString(subMsg ? subMsg : "Updating...", 120, 105);

  const int bx = 26;
  const int by = 134;
  const int bw = 188;
  const int bh = 16;
  const int fillW = ((bw - 4) * pct) / 100;
  tft.fillRoundRect(bx + 1, by + 1, bw - 2, bh - 2, 7, TFT_BLACK);
  tft.drawRoundRect(bx, by, bw, bh, 8, pct >= 100 ? TFT_GREEN : TFT_CYAN);
  if (fillW > 0) {
    int r = (fillW < (bh - 4)) ? (fillW / 2) : 6;
    tft.fillRoundRect(bx + 2, by + 2, fillW, bh - 4, r, pct >= 100 ? TFT_GREEN : TFT_CYAN);
  }

  char pbuf[10];
  snprintf(pbuf, sizeof(pbuf), "%u%%", (unsigned)pct);
  tft.fillRect(70, 162, 100, 22, TFT_BLACK);
  tft.setTextColor(pct >= 100 ? TFT_GREEN : TFT_YELLOW);
  tft.drawString(pbuf, 120, 173);
  tft.endWrite();

  if (pct >= 100) {
    headerDrawn = false;
  }
}

void initDisplay() {
  tft.begin();
  isDisplayReady = true;
  tft.setRotation(displayRotation % 4);
  tft.setFont(&fonts::Font2);
  tft.setTextSize(1);
  tuneST7789DeepBlack();
  refreshBacklightNow();
  showStatus("Booting...", TFT_CYAN);
}

uint8_t brightnessToPwm(uint8_t pct) {
  if (pct == 0) return 0;
  if (pct >= 100) return 255;
  float norm = pct / 100.0f;
  int pwm = (int)(powf(norm, 2.2f) * 255.0f + 0.5f);
  return (uint8_t)constrain(pwm, 2, 255);
}

void tuneST7789DeepBlack() {
  tft.startWrite();
  tft.writeCommand(0x26); // GAMSET G2.2
  tft.writeData(0x01);
  tft.writeCommand(0xBB); // VCOMS ~0.70V giảm hở sáng nền đen IPS
  tft.writeData(0x18);
  tft.endWrite();
}

void showStatus(const char *msg, uint32_t color) {
  stopAnimationState();
  tft.fillScreen(TFT_BLACK);
  tft.setFont(&fonts::Font2);
  tft.setTextDatum(MC_DATUM);
  tft.setTextColor(color);
  tft.setTextSize(1);
  tft.drawString(msg, tft.width() / 2, tft.height() / 2);
}

void showNetworkSplash(const char *line1, const char *line2, uint32_t color) {
  stopAnimationState();
  tft.fillScreen(TFT_BLACK);
  tft.setFont(&fonts::Font2);
  tft.setTextDatum(MC_DATUM);
  tft.setTextColor(color);
  tft.setTextSize(1);
  tft.drawString(line1, tft.width() / 2, tft.height() / 2 - 14);
  tft.setTextColor(TFT_WHITE);
  tft.drawString(line2, tft.width() / 2, tft.height() / 2 + 14);
}

bool renderPhoto(const String &path, bool showLoading, bool useFade) {
  if (path.isEmpty() || !LittleFS.exists(path)) return false;

  if (showLoading) {
    showStatus("Loading...", TFT_YELLOW);
    delay(50);
  }

  uint8_t targetDuty = brightnessToPwm(getEffectiveBrightness());

#if TFT_BL_PIN >= 0
  if (useFade && !showLoading && targetDuty > 0) {
    const int steps = 12;
    for (int i = steps - 1; i >= 0; --i) {
      tft.setBrightness((targetDuty * i) / steps);
      delay(10);
    }
  }
#endif

  bool ok = false;
  if (path.endsWith(".pfa")) {
    ok = loadAndStartPfa(path);
  } else {
    stopAnimationState();
    if (path.endsWith(".jpg") || path.endsWith(".jpeg")) {
      ok = tft.drawJpgFile(LittleFS, path.c_str(), 0, 0);
    } else if (path.endsWith(".bmp")) {
      ok = tft.drawBmpFile(LittleFS, path.c_str(), 0, 0);
    }
    if (ok) {
      String note = readMediaNote(path);
      if (!note.isEmpty()) {
        drawCaptionBanner(note);
      }
      drawCornerClockBadge();
    }
  }
  if (!ok) showStatus("Image Error", TFT_RED);

#if TFT_BL_PIN >= 0
  if (useFade && !showLoading && targetDuty > 0) {
    const int steps = 12;
    for (int i = 1; i <= steps; ++i) {
      tft.setBrightness((targetDuty * i) / steps);
      delay(10);
    }
  } else {
    tft.setBrightness(targetDuty);
  }
#endif

  return ok;
}

void drawBootHoldProgress(uint8_t percent, bool isDanger, bool resetTrack) {
  if (percent > 100) percent = 100;
  const int bx = 18;
  const int by = 186;
  const int bw = 204;
  const int bh = 14;
  const int r  = 7;
  const int innerW = bw - 4;
  const int fillW = (innerW * percent) / 100;

  tft.startWrite();
  if (resetTrack || percent == 0) {
    tft.fillRoundRect(bx + 1, by + 1, bw - 2, bh - 2, r - 1, TFT_BLACK);
  }
  uint32_t borderColor = TFT_DARKGREY;
  if (percent >= 100) {
    borderColor = isDanger ? TFT_RED : TFT_GREEN;
  } else if (percent > 0) {
    borderColor = isDanger ? TFT_ORANGE : TFT_CYAN;
  }
  tft.drawRoundRect(bx, by, bw, bh, r, borderColor);

  if (fillW > 0) {
    uint32_t barColor = isDanger ? TFT_ORANGE : TFT_CYAN;
    if (percent >= 100) barColor = isDanger ? TFT_RED : TFT_GREEN;
    int fillR = (fillW < (bh - 4)) ? (fillW / 2) : (r - 2);
    tft.fillRoundRect(bx + 2, by + 2, fillW, bh - 4, fillR, barColor);
  }
  tft.endWrite();
}

void drawBootMenuScreen() {
  stopAnimationState();
  refreshBacklightNow();
  tft.fillScreen(TFT_BLACK);
  tft.setFont(&fonts::Font2);
  tft.setTextSize(1);
  tft.setTextDatum(TC_DATUM);
  tft.setTextColor(TFT_CYAN);
  tft.drawString("CHON CHE DO", 120, 12);
  tft.drawLine(18, 36, 222, 36, TFT_DARKGREY);

  const char* items[2] = {
    "1. QR Ket noi App",
    "2. Xoa Key bao mat"
  };

  for (int i = 0; i < 2; ++i) {
    int y = 56 + i * 52;
    bool sel = ((int)bootMenuState == i + 1);
    if (sel) {
      tft.fillRoundRect(12, y, 216, 40, 8, (i == 1) ? TFT_ORANGE : TFT_CYAN);
      tft.setTextColor(TFT_BLACK);
    } else {
      tft.drawRoundRect(12, y, 216, 40, 8, TFT_DARKGREY);
      tft.setTextColor(TFT_LIGHTGREY);
    }
    tft.setTextDatum(MC_DATUM);
    tft.drawString(items[i], 120, y + 20);
  }

  drawBootHoldProgress(0, bootMenuState == MENU_RESET_KEYS);

  tft.setFont(&fonts::Font2);
  tft.setTextDatum(BC_DATUM);
  tft.setTextColor(TFT_YELLOW);
  tft.setTextSize(1);
  tft.drawString("Nhan: Doi muc | Giu 3s: Chon", 120, 234);
}

void drawAppPairQrScreen() {
  stopAnimationState();
  bootMenuState = MENU_NONE;
  qrMode = QR_APP_PAIR;
  qrShownAt = millis();
  refreshBacklightNow();

  char pinBuf[7];
  snprintf(pinBuf, sizeof(pinBuf), "%06u", (unsigned)(esp_random() % 1000000));
  currentPairPin = String(pinBuf);
  pairPinFailCount = 0;

  bool inSta = (WiFi.status() == WL_CONNECTED && !apRunning);
  if (!inSta && !apRunning) {
    startPureAPMode();
  }
  String ip = inSta ? WiFi.localIP().toString() : WiFi.softAPIP().toString();

  String payload;
  if (inSta) {
    payload = "{\"t\":\"pf\",\"ip\":\"" + ip + "\",\"pin\":\"" + currentPairPin + "\"}";
  } else {
    payload = "{\"t\":\"pf\",\"ip\":\"" + ip + "\",\"ap\":\"" + apSsid + "\",\"pw\":\"" + apPass + "\",\"pin\":\"" + currentPairPin + "\"}";
  }

  tft.fillScreen(TFT_WHITE);
  tft.qrcode(payload.c_str(), 27, 4, 185, 5);

  tft.setFont(&fonts::Font2);
  tft.setTextDatum(TC_DATUM);
  tft.setTextSize(1);
  if (inSta) {
    tft.setTextColor(TFT_BLACK, TFT_WHITE);
    tft.drawString("QR Ket noi App (Wi-Fi)", 120, 189);
    tft.setTextColor(TFT_DARKGREEN, TFT_WHITE);
    tft.drawString(ip + " | PIN:" + currentPairPin, 120, 206);
    tft.setTextColor(TFT_DARKGREY, TFT_WHITE);
    tft.drawString("Nhan nut 0 de dong", 120, 223);
  } else {
    tft.setTextColor(TFT_BLUE, TFT_WHITE);
    tft.drawString(apSsid + " | MK:" + apPass, 120, 189);
    tft.setTextColor(TFT_DARKGREEN, TFT_WHITE);
    tft.drawString(ip + " | PIN:" + currentPairPin, 120, 206);
    tft.setTextColor(TFT_DARKGREY, TFT_WHITE);
    tft.drawString("Quet App: Noi Wi-Fi + App", 120, 223);
  }
}

void closeQrAndRestore() {
  bootMenuState = MENU_NONE;
  qrMode = QR_NONE;
  triggerQrClose = false;
  currentPairPin = "";
  pairPinFailCount = 0;
  if (!activeFile.isEmpty() && LittleFS.exists(activeFile)) {
    renderPhoto(activeFile, false, true);
  } else {
    refreshBacklightNow();
    showStatus("Frame Ready", TFT_GREEN);
  }
}
