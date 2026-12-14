#pragma once
#include <Arduino.h>

struct BatteryStatus {
  uint16_t milliVolts;
  uint8_t percent;
  bool connected;
};

void initPowerAndDisplayRails();
BatteryStatus readBatteryStatus();
BatteryStatus getCachedBatteryStatus(bool forceRefresh = false);
bool isPowerSwitchPinLow();
void checkPowerSwitch();
void enterKeychainDeepSleep();
