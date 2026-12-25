#include "power_mgr.h"
#include "config.h"
#include "app_state.h"
#include "display_mgr.h"
#include "logic_core.h"
#include <WiFi.h>
#include <driver/gpio.h>
#include <driver/rtc_io.h>
#include <esp_sleep.h>

static BatteryStatus sCachedBat = {0, 0, 0, false};
static uint32_t sLastBatReadAt = 0;

static void releaseRtcHoldIfValid(int pin) {
  if (pin >= 0 && rtc_gpio_is_valid_gpio((gpio_num_t)pin)) {
    rtc_gpio_hold_dis((gpio_num_t)pin);
    rtc_gpio_deinit((gpio_num_t)pin);
  }
}

static void pullLowAndHoldRtcIfValid(int pin) {
  if (pin < 0) return;
  pinMode(pin, OUTPUT);
  digitalWrite(pin, LOW);
  if (rtc_gpio_is_valid_gpio((gpio_num_t)pin)) {
    rtc_gpio_init((gpio_num_t)pin);
    rtc_gpio_set_direction((gpio_num_t)pin, RTC_GPIO_MODE_OUTPUT_ONLY);
    rtc_gpio_set_level((gpio_num_t)pin, 0);
    rtc_gpio_hold_en((gpio_num_t)pin);
  }
}

bool isPowerSwitchPinLow() {
#if POWER_SWITCH_ENABLE && (POWER_SWITCH_PIN >= 0)
  return digitalRead(POWER_SWITCH_PIN) == LOW;
#else
  return false;
#endif
}

void initPowerAndDisplayRails() {
  // 1. Mở khóa toàn bộ các chân màn hình nếu vừa thức dậy từ Deep Sleep
  gpio_deep_sleep_hold_dis();
  releaseRtcHoldIfValid(TFT_SCLK_PIN);
  releaseRtcHoldIfValid(TFT_MOSI_PIN);
  releaseRtcHoldIfValid(TFT_CS_PIN);
  releaseRtcHoldIfValid(TFT_DC_PIN);
  releaseRtcHoldIfValid(TFT_RST_PIN);
  releaseRtcHoldIfValid(TFT_BL_PIN);
  releaseRtcHoldIfValid(TFT_VCC_PIN_1);
  releaseRtcHoldIfValid(TFT_VCC_PIN_2);

#if POWER_SWITCH_ENABLE && (POWER_SWITCH_PIN >= 0)
  releaseRtcHoldIfValid(POWER_SWITCH_PIN);
  pinMode(POWER_SWITCH_PIN, INPUT_PULLUP);
  delay(15);

  if (digitalRead(POWER_SWITCH_PIN) == LOW) {
    // Phát hiện nút gạt đang ở nấc ON (nối GND) -> tự động kích hoạt chế độ công tắc gạt
    if (!powerSwitchArmed) {
      powerSwitchArmed = true;
      prefs.putBool("pwr_sw", true);
    }
  } else if (powerSwitchArmed) {
    // Công tắc đang ở nấc TẮT (hở mạch = HIGH):
    // Cứu hộ an toàn: nếu người dùng bấm RST rồi giữ ngay nút BOOT -> mở khóa chạy bình thường
    if (digitalRead(BUTTON_BOOT_PIN) == LOW) {
      powerSwitchArmed = false;
      prefs.putBool("pwr_sw", false);
    } else {
      // Ngủ sâu ngay lập tức (không nháy sáng màn hình, chỉ ăn vài chục µA)
      enterKeychainDeepSleep();
    }
  }
#endif

  // 2. Bật cặp chân GPIO song song cấp nguồn VCC cho màn ST7789 ở mức dòng tối đa (~40mA/chân)
#if TFT_VCC_PIN_1 >= 0
  pinMode(TFT_VCC_PIN_1, OUTPUT);
  gpio_set_drive_capability((gpio_num_t)TFT_VCC_PIN_1, GPIO_DRIVE_CAP_3);
  digitalWrite(TFT_VCC_PIN_1, HIGH);
#endif
#if TFT_VCC_PIN_2 >= 0
  pinMode(TFT_VCC_PIN_2, OUTPUT);
  gpio_set_drive_capability((gpio_num_t)TFT_VCC_PIN_2, GPIO_DRIVE_CAP_3);
  digitalWrite(TFT_VCC_PIN_2, HIGH);
#endif
  delay(25); // Chờ tụ nguồn trên màn ST7789 nạp ổn định trước khi khởi tạo SPI

  // 3. Cấu hình chân ADC đọc cầu phân áp Pin LiPo (0 - 2.5V với ADC_11db trên ESP32-S2)
#if BAT_ADC_PIN >= 0
  pinMode(BAT_ADC_PIN, INPUT);
  analogSetPinAttenuation(BAT_ADC_PIN, ADC_11db);
#endif
}

static uint8_t lipoMvToPercent(uint16_t mv) {
  return lipoMvToPercentCore(mv);
}

BatteryStatus readBatteryStatus() {
  BatteryStatus st = {0, 0, 0, false};
#if BAT_ADC_PIN >= 0
  // Đọc điện áp ở trạng thái trở kháng cao (High-Z) trước để không bị sai số tụ lọc
  uint32_t sumMv = 0;
  const int samples = 12;
  for (int i = 0; i < samples; ++i) {
    sumMv += analogReadMilliVolts(BAT_ADC_PIN);
  }
  uint32_t pinMv = sumMv / samples;
  uint16_t batMv = computeBatteryMvCore((uint16_t)pinMv, batDividerRatio);

  // Kiểm tra nhanh chân thả nổi (chưa hàn trở phân áp): kéo pulldown nhẹ sẽ tụt về ~0mV,
  // còn có cầu 10k-220k từ Pin >=3V vẫn giữ áp >400mV
  pinMode(BAT_ADC_PIN, INPUT_PULLDOWN);
  delay(6);
  uint32_t pullCheckMv = analogReadMilliVolts(BAT_ADC_PIN);
  pinMode(BAT_ADC_PIN, INPUT);

  if (pullCheckMv < 200 || pinMv < 1200 || batMv > 4650) {
    st.connected = false;
    st.milliVolts = 0;
    st.rawPinMv = 0;
    st.percent = 0;
    sCachedBat = st;
    sLastBatReadAt = millis();
    return st;
  }

  st.connected = true;
  st.rawPinMv = (uint16_t)pinMv;
  st.milliVolts = batMv;
  st.percent = lipoMvToPercent(st.milliVolts);
  sCachedBat = st;
  sLastBatReadAt = millis();
#endif
  return st;
}

bool calibrateBatteryFromActualMv(uint16_t actualBatMv) {
  if (actualBatMv == 0) {
    batDividerRatio = BAT_DIVIDER_RATIO;
    prefs.remove("bat_ratio");
    readBatteryStatus();
    return true;
  }
  BatteryStatus st = readBatteryStatus();
  if (!st.connected || st.rawPinMv == 0) return false;
  float ratio = calcCalibratedDividerRatioCore(st.rawPinMv, actualBatMv);
  if (ratio <= 0.0f) return false;
  batDividerRatio = ratio;
  prefs.putFloat("bat_ratio", batDividerRatio);
  readBatteryStatus();
  return true;
}

BatteryStatus getCachedBatteryStatus(bool forceRefresh) {
  uint32_t now = millis();
  if (forceRefresh || sLastBatReadAt == 0 || (now - sLastBatReadAt >= 6000UL)) {
    return readBatteryStatus();
  }
  return sCachedBat;
}

void enterKeychainDeepSleep() {
  Serial.println("[Power] Vao che do Deep Sleep sieu tiet kiem pin...");
  if (isDisplayReady) {
    stopAnimationPlayback();
  }

  // Bước 1: Ngắt sạch Wi-Fi nếu đang bật
  if (WiFi.getMode() != WIFI_OFF) {
    WiFi.disconnect(true);
    WiFi.mode(WIFI_OFF);
  }

  // Bước 2: Tắt đèn nền & gửi lệnh ngủ 0x10 cho chip màn hình ST7789 (nếu SPI đã khởi tạo)
  if (isDisplayReady) {
#if TFT_BL_PIN >= 0
    tft.setBrightness(0);
    pinMode(TFT_BL_PIN, OUTPUT);
    digitalWrite(TFT_BL_PIN, LOW);
#endif
    tft.startWrite();
    tft.writeCommand(0x28); // DISPOFF
    delay(5);
    tft.writeCommand(0x10); // SLPIN
    tft.endWrite();
    delay(10);
  }

  // Bước 3: Kéo toàn bộ chân tín hiệu & chân nguồn VCC màn hình về LOW và khóa RTC chống rò điện ngược
  pullLowAndHoldRtcIfValid(TFT_BL_PIN);
  pullLowAndHoldRtcIfValid(TFT_CS_PIN);
  pullLowAndHoldRtcIfValid(TFT_DC_PIN);
  pullLowAndHoldRtcIfValid(TFT_RST_PIN);
  pullLowAndHoldRtcIfValid(TFT_MOSI_PIN);
  pullLowAndHoldRtcIfValid(TFT_SCLK_PIN);
  pullLowAndHoldRtcIfValid(TFT_VCC_PIN_1);
  pullLowAndHoldRtcIfValid(TFT_VCC_PIN_2);
  gpio_deep_sleep_hold_en();

  // Bước 4: Tắt bộ nhớ RTC không dùng, bật RTC Pull-up nội cho chân công tắc gạt (2 dây GPIO 3 - GND, 0 µA khi hở)
  esp_sleep_pd_config(ESP_PD_DOMAIN_RTC_SLOW_MEM, ESP_PD_OPTION_OFF);
  esp_sleep_pd_config(ESP_PD_DOMAIN_RTC_FAST_MEM, ESP_PD_OPTION_OFF);
#if POWER_SWITCH_ENABLE && (POWER_SWITCH_PIN >= 0)
  esp_sleep_pd_config(ESP_PD_DOMAIN_RTC_PERIPH, ESP_PD_OPTION_ON);
  if (rtc_gpio_is_valid_gpio((gpio_num_t)POWER_SWITCH_PIN)) {
    rtc_gpio_init((gpio_num_t)POWER_SWITCH_PIN);
    rtc_gpio_set_direction((gpio_num_t)POWER_SWITCH_PIN, RTC_GPIO_MODE_INPUT_ONLY);
    rtc_gpio_pulldown_dis((gpio_num_t)POWER_SWITCH_PIN);
    rtc_gpio_pullup_en((gpio_num_t)POWER_SWITCH_PIN);
  }
  esp_sleep_enable_ext0_wakeup((gpio_num_t)POWER_SWITCH_PIN, 0);
#endif

  Serial.flush();
  esp_deep_sleep_start();
}

void checkPowerSwitch() {
#if POWER_SWITCH_ENABLE && (POWER_SWITCH_PIN >= 0)
  if (isOtaInProgress) return;
  uint32_t now = millis();
  if (powerSwitchGraceUntil > 0 && (int32_t)(now - powerSwitchGraceUntil) < 0) {
    return;
  }

  static uint32_t lowSince = 0;
  static uint32_t highSince = 0;
  static bool sPoweringOff = false;
  if (sPoweringOff) return;

  if (digitalRead(POWER_SWITCH_PIN) == LOW) {
    highSince = 0;
    if (!powerSwitchArmed) {
      if (lowSince == 0) {
        lowSince = now;
      } else if (now - lowSince >= 40) {
        // Tự động nhận diện công tắc gạt vừa được gạt sang ON (nối GND)
        powerSwitchArmed = true;
        prefs.putBool("pwr_sw", true);
        lowSince = 0;
      }
    }
  } else {
    lowSince = 0;
    if (powerSwitchArmed) {
      if (highSince == 0) {
        highSince = now;
      } else if (now - highSince >= POWER_SWITCH_OFF_DEBOUNCE_MS) {
        sPoweringOff = true;
        if (isDisplayReady) {
          showStatus(tr("Tat nguon...", "Power off..."), TFT_CYAN, false);
          smoothBacklightTo(0, POWER_SWITCH_OFF_SPLASH_MS, false);
        }
        enterKeychainDeepSleep();
      }
    } else {
      highSince = 0;
    }
  }
#endif
}

void smartDelayCheckSwitch(uint32_t ms) {
  uint32_t start = millis();
  while (true) {
    checkPowerSwitch();
    uint32_t elapsed = millis() - start;
    if (elapsed >= ms) break;
    uint32_t remain = ms - elapsed;
    delay(remain > 15 ? 15 : remain);
  }
}
