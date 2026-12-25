#pragma once
#include <Arduino.h>

void generateRandomAP(bool saveNvs = true);
void startPureAPMode();
void initWiFiAndPortal();
bool connectHomeWiFi(uint32_t timeoutMs = 8000);
void checkBootButton();
void checkWiFiWatchdog();
void touchNetworkActivity();
void resetAuthLockout();
void enterWifiEcoSleep();
void wakeWifiFromEcoSleep();
void checkWifiEcoMode();
