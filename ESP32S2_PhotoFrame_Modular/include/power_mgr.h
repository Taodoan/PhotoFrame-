#pragma once
#include <Arduino.h>

struct BatteryStatus {
  uint16_t milliVolts;
  uint16_t rawPinMv;
  uint8_t percent;
  bool connected;
};

void initPowerAndDisplayRails();
BatteryStatus readBatteryStatus();
BatteryStatus getCachedBatteryStatus(bool forceRefresh = false);
bool calibrateBatteryFromActualMv(uint16_t actualBatMv);
bool isPowerSwitchPinLow();
void checkPowerSwitch();
void smartDelayCheckSwitch(uint32_t ms);
void enterKeychainDeepSleep();
