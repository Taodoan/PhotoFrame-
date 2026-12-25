#include <Arduino.h>
#include <unity.h>
#include "logic_core.h"

void setUp(void) {}
void tearDown(void) {}

void test_lipo_mv_to_percent_boundaries(void) {
  TEST_ASSERT_EQUAL_UINT8(100, lipoMvToPercentCore(4250));
  TEST_ASSERT_EQUAL_UINT8(100, lipoMvToPercentCore(4180));
  TEST_ASSERT_EQUAL_UINT8(80, lipoMvToPercentCore(4000));
  // 3.925V user real calibration check: 50 + ((3925 - 3820) * 30) / 180 = 67%
  TEST_ASSERT_EQUAL_UINT8(67, lipoMvToPercentCore(3925));
  TEST_ASSERT_EQUAL_UINT8(50, lipoMvToPercentCore(3820));
  TEST_ASSERT_EQUAL_UINT8(20, lipoMvToPercentCore(3680));
  TEST_ASSERT_EQUAL_UINT8(5, lipoMvToPercentCore(3450));
  TEST_ASSERT_EQUAL_UINT8(0, lipoMvToPercentCore(3250));
  TEST_ASSERT_EQUAL_UINT8(0, lipoMvToPercentCore(3000));
  TEST_ASSERT_EQUAL_UINT8(0, lipoMvToPercentCore(0));
}

void test_lipo_mv_monotonic_curve(void) {
  uint8_t prev = 0;
  for (uint16_t mv = 3000; mv <= 4300; mv += 10) {
    uint8_t pct = lipoMvToPercentCore(mv);
    TEST_ASSERT_TRUE(pct >= prev);
    TEST_ASSERT_TRUE(pct <= 100);
    prev = pct;
  }
}

void test_night_window_overnight_wrap(void) {
  // 23:00 (1380) -> 06:30 (390)
  TEST_ASSERT_FALSE(isMinuteInNightWindowCore(1379, 1380, 390));
  TEST_ASSERT_TRUE(isMinuteInNightWindowCore(1380, 1380, 390));
  TEST_ASSERT_TRUE(isMinuteInNightWindowCore(15, 1380, 390));
  TEST_ASSERT_TRUE(isMinuteInNightWindowCore(389, 1380, 390));
  TEST_ASSERT_FALSE(isMinuteInNightWindowCore(390, 1380, 390));
  TEST_ASSERT_FALSE(isMinuteInNightWindowCore(720, 1380, 390));
}

void test_night_window_same_day_and_equal(void) {
  // 01:00 (60) -> 05:00 (300)
  TEST_ASSERT_FALSE(isMinuteInNightWindowCore(59, 60, 300));
  TEST_ASSERT_TRUE(isMinuteInNightWindowCore(60, 60, 300));
  TEST_ASSERT_TRUE(isMinuteInNightWindowCore(180, 60, 300));
  TEST_ASSERT_TRUE(isMinuteInNightWindowCore(299, 60, 300));
  TEST_ASSERT_FALSE(isMinuteInNightWindowCore(300, 60, 300));

  // Equal bounds -> disabled
  TEST_ASSERT_FALSE(isMinuteInNightWindowCore(300, 300, 300));
}

void test_request_authorization_matrix(void) {
  // /api/ota MUST always require an active paired key
  TEST_ASSERT_FALSE(isRequestAuthorizedCore(false, false, false, true));
  TEST_ASSERT_FALSE(isRequestAuthorizedCore(false, false, true, true));
  TEST_ASSERT_FALSE(isRequestAuthorizedCore(false, true, true, true));
  TEST_ASSERT_FALSE(isRequestAuthorizedCore(true, false, true, true));
  TEST_ASSERT_FALSE(isRequestAuthorizedCore(true, false, false, true));
  TEST_ASSERT_TRUE(isRequestAuthorizedCore(true, true, true, true));
  TEST_ASSERT_TRUE(isRequestAuthorizedCore(true, true, false, true));

  // Normal endpoints when unpaired: open ONLY on direct SoftAP, blocked on shared STA Wi-Fi
  TEST_ASSERT_TRUE(isRequestAuthorizedCore(false, false, true, false));
  TEST_ASSERT_FALSE(isRequestAuthorizedCore(false, false, false, false));

  // Normal endpoints when paired: strict key check regardless of AP or STA
  TEST_ASSERT_FALSE(isRequestAuthorizedCore(true, false, true, false));
  TEST_ASSERT_FALSE(isRequestAuthorizedCore(true, false, false, false));
  TEST_ASSERT_TRUE(isRequestAuthorizedCore(true, true, true, false));
  TEST_ASSERT_TRUE(isRequestAuthorizedCore(true, true, false, false));
}

void test_paired_key_list_matching(void) {
  const char *keys = "DeviceKeyAlpha12\r\nDeviceKeyBeta3456\nShort\nDeviceKeyGamma78";

  TEST_ASSERT_FALSE(isKeyInNewlineListCore("", "DeviceKeyAlpha12"));
  TEST_ASSERT_FALSE(isKeyInNewlineListCore(keys, nullptr));
  TEST_ASSERT_FALSE(isKeyInNewlineListCore(nullptr, "DeviceKeyAlpha12"));
  TEST_ASSERT_FALSE(isKeyInNewlineListCore(keys, "Short"));
  TEST_ASSERT_FALSE(isKeyInNewlineListCore(keys, "1234567"));
  TEST_ASSERT_FALSE(isKeyInNewlineListCore(keys, "DeviceKeyAlpha"));   // prefix only
  TEST_ASSERT_FALSE(isKeyInNewlineListCore(keys, "DeviceKeyAlpha123")); // superstring
  TEST_ASSERT_TRUE(isKeyInNewlineListCore(keys, "DeviceKeyAlpha12"));
  TEST_ASSERT_TRUE(isKeyInNewlineListCore(keys, "DeviceKeyBeta3456"));
  TEST_ASSERT_TRUE(isKeyInNewlineListCore(keys, "  DeviceKeyGamma78\n"));
}

void test_auth_lockout_window(void) {
  TEST_ASSERT_FALSE(isAuthLockedNowCore(1000, 0));
  TEST_ASSERT_TRUE(isAuthLockedNowCore(1000, 121000));
  TEST_ASSERT_FALSE(isAuthLockedNowCore(121000, 121000));
  TEST_ASSERT_FALSE(isAuthLockedNowCore(125000, 121000));
  // millis() 32-bit wrap-around check
  TEST_ASSERT_TRUE(isAuthLockedNowCore(0xFFFFFFF0U, 0x00000100U));
  TEST_ASSERT_FALSE(isAuthLockedNowCore(0x00000120U, 0x00000100U));
}

void test_battery_calibration_ratio(void) {
  float ratio = calcCalibratedDividerRatioCore(1950, 3925);
  TEST_ASSERT_FLOAT_WITHIN(0.001f, 2.0128f, ratio);
  TEST_ASSERT_EQUAL_UINT16(3925, computeBatteryMvCore(1950, ratio));

  // Invalid pin or battery voltages must return 0.0f
  TEST_ASSERT_EQUAL_FLOAT(0.0f, calcCalibratedDividerRatioCore(500, 3925));
  TEST_ASSERT_EQUAL_FLOAT(0.0f, calcCalibratedDividerRatioCore(2800, 3925));
  TEST_ASSERT_EQUAL_FLOAT(0.0f, calcCalibratedDividerRatioCore(1950, 2500));
  TEST_ASSERT_EQUAL_FLOAT(0.0f, calcCalibratedDividerRatioCore(1950, 4600));
  // Out-of-bounds ratio (<1.50 or >3.00)
  TEST_ASSERT_EQUAL_FLOAT(0.0f, calcCalibratedDividerRatioCore(2500, 3200));
  TEST_ASSERT_EQUAL_FLOAT(0.0f, calcCalibratedDividerRatioCore(1100, 4200));
}

void test_pfa_header_and_frame_validation(void) {
  uint8_t count = 0;
  uint16_t defDelay = 0;

  // Empty / too small
  const uint8_t validHdr[8] = {'P', 'F', 'A', '1', 2, 120, 0, 0};
  TEST_ASSERT_FALSE(validatePfaHeaderCore(nullptr, 200, count, defDelay));
  TEST_ASSERT_FALSE(validatePfaHeaderCore(validHdr, 10, count, defDelay));

  // Bad magic
  const uint8_t badMagic[8] = {'J', 'P', 'G', '1', 2, 120, 0, 0};
  TEST_ASSERT_FALSE(validatePfaHeaderCore(badMagic, 200, count, defDelay));

  // Invalid frame counts (0 or >24)
  const uint8_t zeroCount[8] = {'P', 'F', 'A', '1', 0, 120, 0, 0};
  const uint8_t hugeCount[8] = {'P', 'F', 'A', '1', 25, 120, 0, 0};
  TEST_ASSERT_FALSE(validatePfaHeaderCore(zeroCount, 200, count, defDelay));
  TEST_ASSERT_FALSE(validatePfaHeaderCore(hugeCount, 200, count, defDelay));

  // Valid header with default delay clamping (<50 -> 100)
  const uint8_t lowDelayHdr[8] = {'P', 'F', 'A', '1', 2, 10, 0, 0};
  TEST_ASSERT_TRUE(validatePfaHeaderCore(lowDelayHdr, 200, count, defDelay));
  TEST_ASSERT_EQUAL_UINT8(2, count);
  TEST_ASSERT_EQUAL_UINT16(100, defDelay);

  // Frame header checks
  uint32_t fSize = 0;
  uint16_t dMs = 0;
  const uint8_t validFhdr[6] = {0x90, 0x01, 0x64, 0x00, 0x00, 0x00}; // delay=400ms, size=100
  TEST_ASSERT_FALSE(validatePfaFrameHeaderCore(validFhdr, 196, 200, 100, fSize, dMs)); // truncated header
  TEST_ASSERT_FALSE(validatePfaFrameHeaderCore(validFhdr, 150, 200, 100, fSize, dMs)); // truncated body

  const uint8_t tinyFhdr[6] = {100, 0, 32, 0, 0, 0}; // size 32 < 64
  TEST_ASSERT_FALSE(validatePfaFrameHeaderCore(tinyFhdr, 8, 200, 100, fSize, dMs));

  const uint8_t hugeFhdr[6] = {100, 0, 0x00, 0x60, 0x01, 0x00}; // size 90112 > 90000
  TEST_ASSERT_FALSE(validatePfaFrameHeaderCore(hugeFhdr, 8, 100000, 100, fSize, dMs));

  TEST_ASSERT_TRUE(validatePfaFrameHeaderCore(validFhdr, 8, 200, 100, fSize, dMs));
  TEST_ASSERT_EQUAL_UINT32(100, fSize);
  TEST_ASSERT_EQUAL_UINT16(400, dMs);
}

void test_boot_hold_verification(void) {
  // Click vs hold threshold (400ms)
  TEST_ASSERT_FALSE(isBootHoldConfirmedCore(0, 400));
  TEST_ASSERT_FALSE(isBootHoldConfirmedCore(200, 400));
  TEST_ASSERT_FALSE(isBootHoldConfirmedCore(399, 400));
  TEST_ASSERT_TRUE(isBootHoldConfirmedCore(400, 400));
  TEST_ASSERT_TRUE(isBootHoldConfirmedCore(1500, 400));
  TEST_ASSERT_TRUE(isBootHoldConfirmedCore(3000, 400));

  // Progress bar MUST stay 0% during 0..400ms, then scale 0..100% over 400..3000ms
  TEST_ASSERT_EQUAL_UINT8(0, calcBootHoldProgressCore(0, 400, 3000));
  TEST_ASSERT_EQUAL_UINT8(0, calcBootHoldProgressCore(399, 400, 3000));
  TEST_ASSERT_EQUAL_UINT8(0, calcBootHoldProgressCore(400, 400, 3000));
  // 400 + 260 = 660ms -> 10%
  TEST_ASSERT_EQUAL_UINT8(10, calcBootHoldProgressCore(660, 400, 3000));
  // 400 + 1300 = 1700ms -> 50%
  TEST_ASSERT_EQUAL_UINT8(50, calcBootHoldProgressCore(1700, 400, 3000));
  // 400 + 2340 = 2740ms -> 90%
  TEST_ASSERT_EQUAL_UINT8(90, calcBootHoldProgressCore(2740, 400, 3000));
  TEST_ASSERT_EQUAL_UINT8(99, calcBootHoldProgressCore(2999, 400, 3000));
  TEST_ASSERT_EQUAL_UINT8(100, calcBootHoldProgressCore(3000, 400, 3000));
  TEST_ASSERT_EQUAL_UINT8(100, calcBootHoldProgressCore(5000, 400, 3000));

  // Degenerate/invalid bounds
  TEST_ASSERT_EQUAL_UINT8(0, calcBootHoldProgressCore(1000, 3000, 3000));
  TEST_ASSERT_EQUAL_UINT8(0, calcBootHoldProgressCore(1000, 4000, 3000));

  // Monotonic progression from 400ms to 3000ms
  uint8_t prev = 0;
  for (uint32_t ms = 0; ms <= 3200; ms += 50) {
    uint8_t pct = calcBootHoldProgressCore(ms, 400, 3000);
    TEST_ASSERT_TRUE(pct >= prev);
    TEST_ASSERT_TRUE(pct <= 100);
    prev = pct;
  }
}

void test_boot_single_click_lock(void) {
  TEST_ASSERT_FALSE(shouldIgnoreBootSingleClickCore(false, false));
  TEST_ASSERT_TRUE(shouldIgnoreBootSingleClickCore(true, false));
  TEST_ASSERT_TRUE(shouldIgnoreBootSingleClickCore(false, true));
  TEST_ASSERT_TRUE(shouldIgnoreBootSingleClickCore(true, true));
}

void setup() {
  delay(200);
  UNITY_BEGIN();
  RUN_TEST(test_lipo_mv_to_percent_boundaries);
  RUN_TEST(test_lipo_mv_monotonic_curve);
  RUN_TEST(test_night_window_overnight_wrap);
  RUN_TEST(test_night_window_same_day_and_equal);
  RUN_TEST(test_request_authorization_matrix);
  RUN_TEST(test_paired_key_list_matching);
  RUN_TEST(test_auth_lockout_window);
  RUN_TEST(test_battery_calibration_ratio);
  RUN_TEST(test_pfa_header_and_frame_validation);
  RUN_TEST(test_boot_hold_verification);
  RUN_TEST(test_boot_single_click_lock);
  UNITY_END();
}

void loop() {}
