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

void setup() {
  delay(200);
  UNITY_BEGIN();
  RUN_TEST(test_lipo_mv_to_percent_boundaries);
  RUN_TEST(test_lipo_mv_monotonic_curve);
  RUN_TEST(test_night_window_overnight_wrap);
  RUN_TEST(test_night_window_same_day_and_equal);
  RUN_TEST(test_request_authorization_matrix);
  RUN_TEST(test_paired_key_list_matching);
  UNITY_END();
}

void loop() {}
