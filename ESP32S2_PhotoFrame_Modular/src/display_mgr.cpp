#include <LittleFS.h>
#include "display_mgr.h"
#include "storage_mgr.h"
#include "app_state.h"
#include "wifi_mgr.h"
#include "power_mgr.h"
#include "logic_core.h"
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

static bool batSliding = false;
static uint8_t sCurrentPwm = 0;

static void setBacklightPwmTracked(uint8_t pwm) {
  sCurrentPwm = pwm;
#if TFT_BL_PIN >= 0
  tft.setBrightness(pwm);
#else
  (void)pwm;
#endif
}

static bool drawSinglePfaFrame(File &f, const AnimFrameDesc &desc) {
  if (desc.size < 64 || desc.size > 90000) return false;
  if (animFrameBuf.size() < desc.size) {
    animFrameBuf.resize(desc.size);
  }
  if (!f.seek(desc.offset)) return false;
  if (f.read(animFrameBuf.data(), desc.size) != desc.size) return false;
  bool overlayUp = (batteryOverlayUntil > 0 || batSliding);
  if (overlayUp) {
    // Freeze top strip while battery pill is visible so PFA frames NEVER blink over it
    tft.setClipRect(0, 40, 240, 200);
  }
  bool ok = tft.drawJpg(animFrameBuf.data(), desc.size, 0, 0);
  if (overlayUp) {
    tft.clearClipRect();
  }
  if (ok) {
    if (!animCaption.isEmpty()) {
      drawCaptionBanner(animCaption);
    }
    if (!overlayUp) {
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
  uint8_t count = 0;
  uint16_t defDelay = 100;
  if (animFile.read(hdr, 8) != 8 || !validatePfaHeaderCore(hdr, total, count, defDelay)) {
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
    uint32_t fSize = 0;
    uint16_t dMs = 100;
    if (animFile.read(fhdr, 6) != 6 ||
        !validatePfaFrameHeaderCore(fhdr, pos, total, defDelay, fSize, dMs)) {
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
  setBacklightPwmTracked(brightnessToPwm(getEffectiveBrightness()));
}

void smoothBacklightTo(uint8_t targetPct, uint16_t durationMs, bool pollSwitch) {
#if TFT_BL_PIN >= 0
  uint8_t targetPwm = brightnessToPwm(targetPct);
  int startPwm = sCurrentPwm;
  if (startPwm == (int)targetPwm) return;
  const int steps = (durationMs >= 160) ? 12 : 8;
  uint16_t stepDelay = durationMs / steps;
  if (stepDelay < 6) stepDelay = 6;
  for (int i = 1; i <= steps; ++i) {
    if (pollSwitch) checkPowerSwitch();
    int pwm = startPwm + ((int)targetPwm - startPwm) * i / steps;
    setBacklightPwmTracked((uint8_t)constrain(pwm, 0, 255));
    delay(stepDelay);
  }
#else
  (void)targetPct;
  (void)durationMs;
  (void)pollSwitch;
#endif
}

bool evaluateNightModeNow() {
  bool wantNight = false;
  if (nightModeEnabled) {
    uint8_t hh = 0, mm = 0;
    if (getSyncedTimeHm(hh, mm)) {
      uint16_t curMin = (uint16_t)hh * 60U + mm;
      wantNight = isMinuteInNightWindowCore(curMin, nightStartMin, nightEndMin);
    }
  }
  bool changed = (wantNight != isNightDimActive);
  isNightDimActive = wantNight;
  return changed;
}

void applyDisplayRotation(uint8_t rotIndex, bool redrawCurrent) {
  uint8_t nextRot = rotIndex % 4;
  bool canFade = redrawCurrent && bootMenuState == MENU_NONE && qrMode == QR_NONE;
  if (canFade) {
    smoothBacklightTo(0, 85);
  }
  displayRotation = nextRot;
  tft.setRotation(displayRotation);
  if (canFade) {
    if (!activeFile.isEmpty() && LittleFS.exists(activeFile)) {
      renderPhoto(activeFile, false, true);
    } else {
      showStatus(tr("San sang", "Frame Ready"), TFT_GREEN, false);
      smoothBacklightTo(getEffectiveBrightness(), 100);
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

static BatteryStatus cachedBatPopup = {0, 0, 0, false};
static int batCurrentY = 8;

static constexpr int BAT_PILL_X = 16;
static constexpr int BAT_PILL_W = 208;
static constexpr int BAT_PILL_H = 30;
static constexpr int BAT_TARGET_Y = 8;
static constexpr int BAT_HIDDEN_Y = -38;
static constexpr int BAT_STRIP_X = 14;
static constexpr int BAT_STRIP_W = 212;
static constexpr int BAT_STRIP_H = 40;

static void drawBatteryPillAt(LovyanGFX &dst, int px, int py) {
  if (py + BAT_PILL_H <= 0) return;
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
    snprintf(label, sizeof(label), "%s %u%% (%.2fV)",
             tr("Pin:", "Bat:"),
             (unsigned)cachedBatPopup.percent,
             cachedBatPopup.milliVolts / 1000.0f);
  } else {
    snprintf(label, sizeof(label), tr("Pin: Chua gan (G%d)", "Bat: None (GPIO%d)"), BAT_ADC_PIN);
  }

  // Dark rounded pill card with subtle inner bevel border
  dst.fillRoundRect(px + 1, py + 2, BAT_PILL_W, BAT_PILL_H, 10, 0x0000);
  dst.fillRoundRect(px, py, BAT_PILL_W, BAT_PILL_H, 10, 0x10A2);
  dst.drawRoundRect(px, py, BAT_PILL_W, BAT_PILL_H, 10, accent);
  dst.drawFastHLine(px + 10, py + 1, BAT_PILL_W - 20, 0x39E7);

  // Crisp battery icon on left
  const int bx = px + 11, by = py + 8, bw = 24, bh = 14;
  dst.drawRoundRect(bx, by, bw, bh, 3, TFT_WHITE);
  dst.fillRoundRect(bx + bw, by + 3, 3, 8, 1, TFT_WHITE);
  if (cachedBatPopup.connected && cachedBatPopup.percent > 0) {
    int fw = ((bw - 4) * cachedBatPopup.percent) / 100;
    if (fw < 2) fw = 2;
    dst.fillRoundRect(bx + 2, by + 2, fw, bh - 4, 1, accent);
  }

  dst.setFont(&fonts::Font2);
  dst.setTextSize(1);
  dst.setTextDatum(ML_DATUM);
  dst.setTextColor(TFT_WHITE);
  dst.drawString(label, bx + bw + 11, py + BAT_PILL_H / 2 + 1);
}

bool isBatteryOverlayVisible() {
  return batSliding || batteryOverlayUntil > 0;
}

void forceClearBatteryOverlay() {
  batteryOverlayUntil = 0;
  batSliding = false;
  batCurrentY = BAT_TARGET_Y;
}

void drawBatteryOverlayBadge() {
  tft.startWrite();
  drawBatteryPillAt(tft, BAT_PILL_X, batCurrentY);
  tft.endWrite();
}

static bool loadBatteryTopStrip(lgfx::LGFX_Sprite &bg) {
  bg.setColorDepth(16);
  if (!bg.createSprite(BAT_STRIP_W, BAT_STRIP_H)) {
    return false;
  }
  bg.fillScreen(TFT_BLACK);
  if (!activeFile.isEmpty() && LittleFS.exists(activeFile)) {
    if (activeFile.endsWith(".jpg") || activeFile.endsWith(".jpeg")) {
      bg.drawJpgFile(LittleFS, activeFile.c_str(), -BAT_STRIP_X, 0);
    } else if (activeFile.endsWith(".bmp")) {
      bg.drawBmpFile(LittleFS, activeFile.c_str(), -BAT_STRIP_X, 0);
    } else if (activeFile.endsWith(".pfa") && animFrameCount >= 1) {
      size_t fsz = animFrames[animCurIndex].size;
      if (animFrameBuf.size() >= fsz && fsz >= 64) {
        bg.drawJpg(animFrameBuf.data(), fsz, -BAT_STRIP_X, 0);
      }
    }
  } else {
    bg.deleteSprite();
    return false;
  }
  return true;
}

static void animateBatterySlide(bool slideDown) {
  static const int8_t downYs[] = {-30, -22, -14, -8, -3, 1, 4, 6, 7, 8};
  static const int8_t upYs[]   = {7, 4, -1, -7, -15, -24, -32, -38};
  const int8_t *seq = slideDown ? downYs : upYs;
  const int count = slideDown ? (int)(sizeof(downYs) / sizeof(downYs[0]))
                              : (int)(sizeof(upYs) / sizeof(upYs[0]));

  // Transient top-strip sprites (212x40x2 = ~16.9 KB each); freed immediately after animation
  lgfx::LGFX_Sprite bg(&tft);
  lgfx::LGFX_Sprite comp(&tft);
  bool hasBg = (ESP.getMaxAllocHeap() >= 36000) && loadBatteryTopStrip(bg);
  bool hasComp = false;
  if (hasBg && ESP.getMaxAllocHeap() >= 26000) {
    comp.setColorDepth(16);
    hasComp = comp.createSprite(BAT_STRIP_W, BAT_STRIP_H);
  }

  if (hasBg && hasComp) {
    for (int i = 0; i < count; ++i) {
      checkPowerSwitch();
      batCurrentY = seq[i];
      bg.pushSprite(&comp, 0, 0);
      drawBatteryPillAt(comp, BAT_PILL_X - BAT_STRIP_X, batCurrentY);
      tft.startWrite();
      comp.pushSprite(&tft, BAT_STRIP_X, 0);
      tft.endWrite();
      delay(10);
    }
    if (!slideDown) {
      tft.startWrite();
      bg.pushSprite(&tft, BAT_STRIP_X, 0);
      tft.endWrite();
      drawCornerClockBadge();
    }
  } else if (hasBg) {
    // Non-overlapping partial strip restore: NEVER erase behind the pill body (zero blink!)
    for (int i = 0; i < count; ++i) {
      checkPowerSwitch();
      int y = seq[i];
      batCurrentY = y;
      tft.startWrite();
      if (slideDown) {
        if (y > 0) {
          tft.setClipRect(BAT_STRIP_X, 0, BAT_STRIP_W, y);
          bg.pushSprite(&tft, BAT_STRIP_X, 0);
        }
      } else {
        int clearY = y + BAT_PILL_H;
        if (clearY < 0) clearY = 0;
        if (clearY < BAT_STRIP_H) {
          tft.setClipRect(BAT_STRIP_X, clearY, BAT_STRIP_W, BAT_STRIP_H - clearY);
          bg.pushSprite(&tft, BAT_STRIP_X, 0);
        }
      }
      tft.setClipRect(BAT_STRIP_X, 0, BAT_STRIP_W, BAT_STRIP_H);
      drawBatteryPillAt(tft, BAT_PILL_X, y);
      tft.clearClipRect();
      tft.endWrite();
      delay(12);
    }
    if (!slideDown) {
      tft.startWrite();
      bg.pushSprite(&tft, BAT_STRIP_X, 0);
      tft.endWrite();
      drawCornerClockBadge();
    }
  } else {
    batCurrentY = slideDown ? BAT_TARGET_Y : BAT_HIDDEN_Y;
    if (slideDown) {
      drawBatteryOverlayBadge();
    } else if (!activeFile.isEmpty() && LittleFS.exists(activeFile)) {
      renderPhoto(activeFile, false, false);
    } else {
      showStatus(tr("San sang", "Frame Ready"), TFT_GREEN, false);
    }
  }

  if (hasComp) comp.deleteSprite();
  if (hasBg) bg.deleteSprite();
}

void showBatteryPopup5s() {
  if (batSliding || batteryOverlayUntil > 0) return;
  batSliding = true;
  cachedBatPopup = getCachedBatteryStatus(true);
  if (isNightDimActive && nightBrightPct < 25) {
    smoothBacklightTo(35, 90);
  }
  batCurrentY = BAT_HIDDEN_Y;
  animateBatterySlide(true);
  batCurrentY = BAT_TARGET_Y;
  batteryOverlayUntil = millis() + BAT_OVERLAY_MS;
  batSliding = false;
}

void hideBatteryOverlaySmooth() {
  if (batSliding || batteryOverlayUntil == 0) return;
  batSliding = true;
  if (!activeFile.isEmpty() && LittleFS.exists(activeFile)) {
    animateBatterySlide(false);
  } else {
    showStatus(tr("San sang", "Frame Ready"), TFT_GREEN, true);
  }
  batteryOverlayUntil = 0;
  batCurrentY = BAT_TARGET_Y;
  batSliding = false;
  smoothBacklightTo(getEffectiveBrightness(), 110);
}

void drawOtaProgressScreen(uint8_t pct, const char *subMsg) {
  if (pct > 100) pct = 100;
  static bool headerDrawn = false;
  static uint8_t lastPctVal = 255;
  static int lastFillW = 0;
  const int bx = 26, by = 134, bw = 188, bh = 16;

  if (pct == 0 || !headerDrawn) {
    stopAnimationState();
    forceClearBatteryOverlay();
    smoothBacklightTo(0, 70);
    tft.fillScreen(TFT_BLACK);
    tft.setFont(&fonts::Font2);
    tft.setTextSize(1);
    tft.setTextDatum(TC_DATUM);
    tft.setTextColor(TFT_CYAN);
    tft.drawString(tr("Cap nhat OTA", "OTA Firmware Update"), 120, 46);
    tft.drawRoundRect(bx, by, bw, bh, 8, TFT_CYAN);
    tft.fillRoundRect(bx + 1, by + 1, bw - 2, bh - 2, 7, 0x0841);
    headerDrawn = true;
    lastPctVal = 255;
    lastFillW = 0;
    smoothBacklightTo(currentBrightness < 45 ? 45 : currentBrightness, 90);
  }

  tft.startWrite();
  if (subMsg || pct == 0 || pct >= 100) {
    tft.fillRect(10, 92, 220, 22, TFT_BLACK);
    tft.setFont(&fonts::Font2);
    tft.setTextSize(1);
    tft.setTextDatum(MC_DATUM);
    tft.setTextColor(TFT_WHITE);
    tft.drawString(subMsg ? subMsg : tr("Dang cap nhat...", "Updating..."), 120, 103);
  }

  const int fillW = ((bw - 4) * pct) / 100;
  uint32_t barColor = pct >= 100 ? TFT_GREEN : TFT_CYAN;
  if (fillW > lastFillW || pct >= 100) {
    if (pct >= 100) {
      tft.drawRoundRect(bx, by, bw, bh, 8, TFT_GREEN);
    }
    int r = (fillW < (bh - 4)) ? (fillW / 2) : 6;
    tft.fillRoundRect(bx + 2, by + 2, fillW, bh - 4, r, barColor);
    lastFillW = fillW;
  }

  if (pct != lastPctVal) {
    char pbuf[10];
    snprintf(pbuf, sizeof(pbuf), "%u%%", (unsigned)pct);
    tft.fillRect(75, 162, 90, 22, TFT_BLACK);
    tft.setFont(&fonts::Font2);
    tft.setTextDatum(MC_DATUM);
    tft.setTextColor(pct >= 100 ? TFT_GREEN : TFT_YELLOW);
    tft.drawString(pbuf, 120, 173);
    lastPctVal = pct;
  }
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
  setBacklightPwmTracked(0);
  showStatus(tr("Dang khoi dong...", "Booting..."), TFT_CYAN, true);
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

void showStatus(const char *msg, uint32_t color, bool smoothFade) {
  stopAnimationState();
  forceClearBatteryOverlay();
  if (smoothFade) {
    smoothBacklightTo(0, 75);
  }
  tft.fillScreen(TFT_BLACK);
  tft.fillRoundRect(16, 86, 208, 68, 12, 0x0841);
  tft.drawRoundRect(16, 86, 208, 68, 12, color);
  tft.fillRoundRect(92, 92, 56, 3, 1, color);
  tft.setFont(&fonts::Font2);
  tft.setTextDatum(MC_DATUM);
  tft.setTextColor(TFT_WHITE);
  tft.setTextSize(1);
  tft.drawString(msg, tft.width() / 2, tft.height() / 2 + 4);
  if (smoothFade) {
    smoothBacklightTo(getEffectiveBrightness(), 95);
  }
}

void showNetworkSplash(const char *line1, const char *line2, uint32_t color) {
  stopAnimationState();
  forceClearBatteryOverlay();
  smoothBacklightTo(0, 75);
  tft.fillScreen(TFT_BLACK);
  tft.fillRoundRect(14, 78, 212, 84, 12, 0x0841);
  tft.drawRoundRect(14, 78, 212, 84, 12, color);
  tft.fillRoundRect(88, 85, 64, 3, 1, color);
  tft.setFont(&fonts::Font2);
  tft.setTextDatum(MC_DATUM);
  tft.setTextColor(color);
  tft.setTextSize(1);
  tft.drawString(line1, tft.width() / 2, tft.height() / 2 - 10);
  tft.setTextColor(TFT_WHITE);
  tft.drawString(line2, tft.width() / 2, tft.height() / 2 + 16);
  smoothBacklightTo(getEffectiveBrightness(), 95);
}

bool renderPhoto(const String &path, bool showLoading, bool useFade) {
  if (path.isEmpty() || !LittleFS.exists(path)) return false;

  if (showLoading) {
    showStatus(tr("Dang tai anh...", "Loading..."), TFT_YELLOW, true);
    smartDelayCheckSwitch(40);
  }

  uint8_t targetPct = getEffectiveBrightness();
  if (useFade && !showLoading) {
    smoothBacklightTo(0, 95);
  }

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
      if (isBatteryOverlayVisible()) {
        drawBatteryOverlayBadge();
      } else {
        drawCornerClockBadge();
      }
    }
  }
  if (!ok) showStatus(tr("Loi doc anh", "Image Error"), TFT_RED, false);

  if (useFade || showLoading) {
    smoothBacklightTo(targetPct, 110);
  } else {
    setBacklightPwmTracked(brightnessToPwm(targetPct));
  }

  return ok;
}

void drawBootHoldProgress(uint8_t percent, bool isDanger, bool resetTrack) {
  if (percent > 100) percent = 100;
  const int bx = 14;
  const int by = 194;
  const int bw = 212;
  const int bh = 14;
  const int r  = 7;
  const int innerW = bw - 4;
  const int fillW = (innerW * percent) / 100;

  tft.startWrite();
  if (resetTrack || percent == 0) {
    tft.fillRoundRect(bx + 1, by + 1, bw - 2, bh - 2, r - 1, 0x0841);
  }
  uint32_t borderColor = 0x4208;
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

static String truncateFit(const String &s, size_t maxChars) {
  if (s.length() <= maxChars) return s;
  return s.substring(0, maxChars > 2 ? maxChars - 2 : maxChars) + "..";
}

static void drawBootMenuItem(int i, bool sel) {
  static const uint32_t selColors[4] = {TFT_CYAN, TFT_GREEN, TFT_ORANGE, TFT_RED};
  const char *label = (i == 0) ? tr("1. QR Ket noi App", "1. App Pair QR") :
                      (i == 1) ? tr("2. QR Wi-Fi", "2. Wi-Fi QR") :
                      (i == 2) ? tr("3. Xoa Key bao mat", "3. Reset Keys") :
                                 tr("4. Reset cai dat", "4. Factory Reset");
  int y = 46 + i * 36;
  if (sel) {
    tft.fillRoundRect(12, y, 216, 32, 8, selColors[i]);
    tft.setTextColor(i == 3 ? TFT_WHITE : TFT_BLACK);
  } else {
    tft.fillRoundRect(12, y, 216, 32, 8, 0x0841);
    tft.drawRoundRect(12, y, 216, 32, 8, 0x39E7);
    tft.fillRoundRect(17, y + 8, 3, 16, 1, selColors[i]);
    tft.setTextColor(TFT_LIGHTGREY);
  }
  tft.setFont(&fonts::Font2);
  tft.setTextSize(1);
  tft.setTextDatum(MC_DATUM);
  tft.drawString(label, 120, y + 16);
}

void drawBootMenuScreen(int prevSel) {
  int curSel = (int)bootMenuState - 1;
  bool isDanger = (bootMenuState == MENU_RESET_KEYS || bootMenuState == MENU_FACTORY_RESET);

  // Partial zero-flash update when switching items inside an already-open menu
  if (prevSel >= 0 && prevSel < 4 && curSel >= 0 && curSel < 4) {
    tft.startWrite();
    if (prevSel != curSel) {
      drawBootMenuItem(prevSel, false);
      drawBootMenuItem(curSel, true);
    }
    tft.endWrite();
    drawBootHoldProgress(0, isDanger, true);
    return;
  }

  stopAnimationState();
  forceClearBatteryOverlay();
  smoothBacklightTo(0, 75);
  tft.fillScreen(TFT_BLACK);
  tft.setFont(&fonts::Font2);
  tft.setTextSize(1);
  tft.setTextDatum(TC_DATUM);
  tft.setTextColor(TFT_CYAN);
  tft.drawString(tr("CHON CHE DO", "BOOT MENU"), 120, 3);

  // Compact Wi-Fi info strip (STA SSID when connected, or AP SSID in AP mode)
  bool inSta = (WiFi.status() == WL_CONNECTED && !apRunning);
  uint32_t netColor = inSta ? TFT_GREEN : TFT_CYAN;
  tft.fillRoundRect(10, 22, 220, 19, 6, 0x1082);
  tft.drawRoundRect(10, 22, 220, 19, 6, netColor);
  tft.fillCircle(20, 31, 3, netColor);
  String netText = inSta
      ? (String("Wi-Fi: ") + truncateFit(staSsid, 19))
      : (String("AP: ") + truncateFit(apSsid, 22));
  tft.setTextDatum(ML_DATUM);
  tft.setTextColor(TFT_WHITE);
  tft.drawString(netText, 29, 32);

  for (int i = 0; i < 4; ++i) {
    drawBootMenuItem(i, curSel == i);
  }

  drawBootHoldProgress(0, isDanger, true);

  tft.setFont(&fonts::Font2);
  tft.setTextDatum(BC_DATUM);
  tft.setTextColor(TFT_YELLOW);
  tft.setTextSize(1);
  tft.drawString(tr("Nhan: Doi | Giu 3s: Chon", "Tap: Next | Hold 3s: OK"), 120, 234);
  smoothBacklightTo(getEffectiveBrightness(), 90);
}

static String escapeWifiQrField(const String &s) {
  String out;
  out.reserve(s.length() + 4);
  for (size_t i = 0; i < s.length(); ++i) {
    char c = s[i];
    if (c == '\\' || c == ';' || c == ',' || c == ':') {
      out += '\\';
    }
    out += c;
  }
  return out;
}

static void ensureUsableApForQr() {
  bool inSta = (WiFi.status() == WL_CONNECTED && !apRunning);
  if (inSta) {
    WiFi.mode(WIFI_AP_STA);
    WiFi.softAP(apSsid.c_str(), apPass.c_str(), WiFi.channel(), 0, 2);
    WiFi.setTxPower(STA_TX_POWER);
    tempApForQr = true;
  } else if (!apRunning) {
    startPureAPMode();
    tempApForQr = false;
  }
}

static void stopTempApIfActive() {
  if (!tempApForQr) return;
  WiFi.softAPdisconnect(true);
  WiFi.mode(WIFI_STA);
  WiFi.setTxPower(STA_TX_POWER);
  tempApForQr = false;
}

static void drawWifiQrDots(LovyanGFX &dst, uint8_t page, uint32_t activeCol, uint32_t inactiveCol) {
  if (page == 0) {
    dst.fillCircle(112, 230, 3, activeCol);
    dst.drawCircle(128, 230, 3, inactiveCol);
  } else {
    dst.drawCircle(112, 230, 3, inactiveCol);
    dst.fillCircle(128, 230, 3, activeCol);
  }
}

static void renderWifiQrPageInto(
    LovyanGFX &dst,
    uint8_t page,
    bool hasPage2,
    uint32_t cBg,
    uint32_t cFg,
    uint32_t cAccent,
    uint32_t cHint) {
  bool isApPage = (page == 0);
  String ssid = isApPage ? apSsid : staSsid;
  String pass = isApPage ? apPass : staPass;
  String payload = pass.isEmpty()
      ? ("WIFI:T:nopass;S:" + escapeWifiQrField(ssid) + ";;")
      : ("WIFI:T:WPA;S:" + escapeWifiQrField(ssid) + ";P:" + escapeWifiQrField(pass) + ";;");

  dst.fillScreen(cBg);
  dst.drawRoundRect(2, 2, 236, 236, 8, cAccent);
  dst.qrcode(payload.c_str(), 37, 6, 166, 3);

  dst.setFont(&fonts::Font2);
  dst.setTextDatum(TC_DATUM);
  dst.setTextSize(1);
  dst.setTextColor(cAccent, cBg);
  dst.drawString(isApPage ? tr("QR Wi-Fi AP", "AP Wi-Fi QR") : tr("QR Wi-Fi", "Wi-Fi QR"), 120, 175);
  dst.setTextColor(cFg, cBg);
  dst.drawString(isApPage ? (apSsid + tr(" | MK:", " | PW:") + apPass) : truncateFit(ssid, 26), 120, 192);
  dst.setTextColor(cHint, cBg);
  if (isApPage && hasPage2) {
    dst.drawString(tr("Nhan 0: Xem Wi-Fi", "Tap 0: Next Wi-Fi"), 120, 209);
  } else {
    dst.drawString(tr("Nhan 0: Dong", "Tap 0: Close"), 120, 209);
  }
  if (hasPage2) {
    drawWifiQrDots(dst, page, cAccent, cHint);
  }
}

void drawAppPairQrScreen() {
  stopAnimationState();
  forceClearBatteryOverlay();
  if (wifiEcoSleeping) {
    wakeWifiFromEcoSleep();
  }
  resetAuthLockout();
  bootMenuState = MENU_NONE;
  qrMode = QR_APP_PAIR;
  qrShownAt = millis();
  smoothBacklightTo(0, 75);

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
  tft.drawRoundRect(2, 2, 236, 236, 8, TFT_CYAN);
  tft.qrcode(payload.c_str(), 29, 6, 182, 4);

  tft.setFont(&fonts::Font2);
  tft.setTextDatum(TC_DATUM);
  tft.setTextSize(1);
  if (inSta) {
    tft.setTextColor(TFT_BLACK, TFT_WHITE);
    tft.drawString(tr("QR Ket noi App (Wi-Fi)", "App Pair QR (Wi-Fi)"), 120, 189);
    tft.setTextColor(TFT_DARKGREEN, TFT_WHITE);
    tft.drawString(ip + " | PIN:" + currentPairPin, 120, 206);
    tft.setTextColor(TFT_DARKGREY, TFT_WHITE);
    tft.drawString(tr("Nhan nut 0 de dong", "Tap BOOT to close"), 120, 223);
  } else {
    tft.setTextColor(TFT_BLUE, TFT_WHITE);
    tft.drawString(apSsid + tr(" | MK:", " | PW:") + apPass, 120, 189);
    tft.setTextColor(TFT_DARKGREEN, TFT_WHITE);
    tft.drawString(ip + " | PIN:" + currentPairPin, 120, 206);
    tft.setTextColor(TFT_DARKGREY, TFT_WHITE);
    tft.drawString(tr("Quet App: Noi Wi-Fi+App", "Scan in App to connect"), 120, 223);
  }
  smoothBacklightTo(getEffectiveBrightness(), 95);
}

void drawWifiQrScreen(uint8_t page) {
  stopAnimationState();
  forceClearBatteryOverlay();
  if (wifiEcoSleeping) {
    wakeWifiFromEcoSleep();
  }
  bootMenuState = MENU_NONE;
  qrMode = QR_WIFI;
  bool hasPage2 = !staSsid.isEmpty();
  wifiQrPage = (page == 1 && hasPage2) ? 1 : 0;
  currentPairPin = "";
  pairPinFailCount = 0;
  qrShownAt = millis();

  smoothBacklightTo(0, 75);
  ensureUsableApForQr();
  uint32_t accent = (wifiQrPage == 0) ? TFT_BLUE : TFT_DARKGREEN;
  renderWifiQrPageInto(tft, wifiQrPage, hasPage2, TFT_WHITE, TFT_BLACK, accent, TFT_DARKGREY);
  smoothBacklightTo(getEffectiveBrightness(), 95);
}

void slideWifiQrToNextPage() {
  if (qrMode != QR_WIFI) return;
  bool hasPage2 = !staSsid.isEmpty();
  if (!hasPage2 || wifiQrPage >= 1) {
    closeQrAndRestore();
    return;
  }

  qrShownAt = millis();
  // Two 1-bit palette sprites (240x240/8 = 7.2 KB each = 14.4 KB transient, NOT 115 KB!)
  lgfx::LGFX_Sprite p1(&tft);
  lgfx::LGFX_Sprite p2(&tft);
  bool ok = false;
  if (ESP.getMaxAllocHeap() >= 28000) {
    p1.setColorDepth(1);
    p2.setColorDepth(1);
    if (p1.createSprite(240, 240) && p2.createSprite(240, 240)) {
      p1.setPaletteColor(0, TFT_BLACK);
      p1.setPaletteColor(1, TFT_WHITE);
      p2.setPaletteColor(0, TFT_BLACK);
      p2.setPaletteColor(1, TFT_WHITE);
      renderWifiQrPageInto(p1, 0, true, 1, 0, 0, 0);
      renderWifiQrPageInto(p2, 1, true, 1, 0, 0, 0);
      ok = true;
    }
  }

  if (ok) {
    static const int16_t offsets[] = {24, 62, 108, 156, 198, 224, 240};
    for (size_t i = 0; i < sizeof(offsets) / sizeof(offsets[0]); ++i) {
      checkPowerSwitch();
      int ox = offsets[i];
      tft.startWrite();
      if (ox < 240) p1.pushSprite(&tft, -ox, 0);
      p2.pushSprite(&tft, 240 - ox, 0);
      tft.endWrite();
    }
    p1.deleteSprite();
    p2.deleteSprite();
    wifiQrPage = 1;
    // Apply crisp color accent border, title, and page dots cleanly in-place
    tft.startWrite();
    tft.drawRoundRect(2, 2, 236, 236, 8, TFT_DARKGREEN);
    tft.setFont(&fonts::Font2);
    tft.setTextDatum(TC_DATUM);
    tft.setTextSize(1);
    tft.setTextColor(TFT_DARKGREEN, TFT_WHITE);
    tft.drawString(tr("QR Wi-Fi", "Wi-Fi QR"), 120, 175);
    drawWifiQrDots(tft, 1, TFT_DARKGREEN, TFT_DARKGREY);
    tft.endWrite();
  } else {
    p1.deleteSprite();
    p2.deleteSprite();
    smoothBacklightTo(0, 80);
    wifiQrPage = 1;
    renderWifiQrPageInto(tft, 1, true, TFT_WHITE, TFT_BLACK, TFT_DARKGREEN, TFT_DARKGREY);
    smoothBacklightTo(getEffectiveBrightness(), 90);
  }
}

void closeQrAndRestore() {
  stopTempApIfActive();
  bootMenuState = MENU_NONE;
  qrMode = QR_NONE;
  wifiQrPage = 0;
  pendingQrMode = -1;
  triggerQrClose = false;
  currentPairPin = "";
  pairPinFailCount = 0;
  forceClearBatteryOverlay();
  if (!activeFile.isEmpty() && LittleFS.exists(activeFile)) {
    renderPhoto(activeFile, false, true);
  } else {
    showStatus(tr("San sang", "Frame Ready"), TFT_GREEN, true);
  }
}
