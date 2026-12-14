#pragma once
#include <Arduino.h>
#include <LittleFS.h>
#include <LovyanGFX.hpp>
#include "config.h"

class LGFX : public lgfx::LGFX_Device {
  lgfx::Panel_ST7789 panel;
  lgfx::Bus_SPI bus;
  lgfx::Light_PWM light;
public:
  LGFX(void) {
    {
      auto cfg = bus.config();
      cfg.spi_host = SPI2_HOST;
      cfg.spi_mode = 0;
      cfg.freq_write = TFT_SPI_FREQ;
#if !TFT_USE_DMA
      cfg.dma_channel = 0;
#endif
      cfg.pin_sclk = TFT_SCLK_PIN;
      cfg.pin_mosi = TFT_MOSI_PIN;
      cfg.pin_miso = TFT_MISO_PIN;
      cfg.pin_dc   = TFT_DC_PIN;
      bus.config(cfg);
      panel.setBus(&bus);
    }
    {
      auto cfg = panel.config();
      cfg.pin_cs  = TFT_CS_PIN;
      cfg.pin_rst = TFT_RST_PIN;
      cfg.memory_width  = 240;
      cfg.memory_height = 240;
      cfg.panel_width   = 240;
      cfg.panel_height  = 240;
      cfg.offset_rotation = 0;
      cfg.invert = true;
      panel.config(cfg);
    }
#if TFT_BL_PIN >= 0
    {
      auto cfg = light.config();
      cfg.pin_bl = TFT_BL_PIN;
      cfg.freq = 1000;
      cfg.pwm_channel = 0;
      cfg.invert = false;
      light.config(cfg);
      panel.setLight(&light);
    }
#endif
    setPanel(&panel);
  }
};

extern LGFX tft;

void initDisplay();
uint8_t brightnessToPwm(uint8_t pct);
uint8_t getEffectiveBrightness();
void refreshBacklightNow();
bool evaluateNightModeNow();
void applyDisplayRotation(uint8_t rotIndex, bool redrawCurrent = true);
bool getSyncedTimeHm(uint8_t &outHour, uint8_t &outMin);
void drawCornerClockBadge();
void showBatteryPopup5s();
void drawBatteryOverlayBadge();
void drawOtaProgressScreen(uint8_t pct, const char *subMsg);
void tuneST7789DeepBlack();
void showStatus(const char *msg, uint32_t color = TFT_WHITE);
void showNetworkSplash(const char *line1, const char *line2, uint32_t color);
bool renderPhoto(const String &path, bool showLoading = false, bool useFade = false);
void tickAnimation();
bool isAnimationPlaying();
void stopAnimationPlayback();
void stopAnimationIfPath(const String &path);
void releaseAnimationBuffer();
void drawCaptionBanner(const String &text);
void drawBootMenuScreen();
void drawBootHoldProgress(uint8_t percent, bool isDanger = false, bool resetTrack = true);
void drawAppPairQrScreen();
void closeQrAndRestore();
