#pragma once
#include <stdint.h>
#include <stddef.h>

/**
 * Pure, hardware-independent core helpers for battery estimation, night mode,
 * and authorization rules so they can be verified cleanly on host & target.
 */

constexpr uint8_t lipoMvToPercentCore(uint16_t mv) {
  return (mv >= 4180) ? 100 :
         (mv >= 4000) ? static_cast<uint8_t>(80 + ((mv - 4000) * 20) / 180) :
         (mv >= 3820) ? static_cast<uint8_t>(50 + ((mv - 3820) * 30) / 180) :
         (mv >= 3680) ? static_cast<uint8_t>(20 + ((mv - 3680) * 30) / 140) :
         (mv >= 3450) ? static_cast<uint8_t>(5 + ((mv - 3450) * 15) / 230) :
         (mv >= 3250) ? static_cast<uint8_t>(((mv - 3250) * 5) / 200) : 0;
}

constexpr bool isMinuteInNightWindowCore(uint16_t curMin, uint16_t startMin, uint16_t endMin) {
  return (startMin < endMin) ? (curMin >= startMin && curMin < endMin) :
         (startMin > endMin) ? (curMin >= startMin || curMin < endMin) : false;
}

/**
 * Authorization policy:
 * - /api/ota ALWAYS requires an active paired key (even on SoftAP setup).
 * - Other endpoints require a valid paired key once any device is paired.
 * - Before any device is paired, endpoints are open ONLY during direct SoftAP
 *   setup (random WPA2 password), never on shared STA home/public Wi-Fi.
 */
constexpr bool isRequestAuthorizedCore(
    bool hasPairedDevices,
    bool keyMatches,
    bool isDirectApMode,
    bool isOtaEndpoint) {
  return isOtaEndpoint ? (hasPairedDevices && keyMatches)
                       : (hasPairedDevices ? keyMatches : isDirectApMode);
}

inline bool isKeyInNewlineListCore(const char *rawList, const char *candidateKey) {
  if (!rawList || !candidateKey) return false;

  auto isTrimSpace = [](char c) -> bool {
    return c == ' ' || c == '\t' || c == '\r' || c == '\n';
  };

  size_t cStart = 0;
  while (candidateKey[cStart] != '\0' && isTrimSpace(candidateKey[cStart])) {
    ++cStart;
  }
  size_t cEnd = cStart;
  while (candidateKey[cEnd] != '\0') {
    ++cEnd;
  }
  while (cEnd > cStart && isTrimSpace(candidateKey[cEnd - 1])) {
    --cEnd;
  }

  size_t cLen = cEnd - cStart;
  if (cLen < 8 || cLen > 64) return false;

  bool found = false;
  size_t i = 0;
  while (rawList[i] != '\0') {
    size_t lineStart = i;
    while (rawList[i] != '\0' && rawList[i] != '\n') {
      ++i;
    }
    size_t lineEnd = i;
    if (rawList[i] == '\n') {
      ++i;
    }

    while (lineStart < lineEnd && isTrimSpace(rawList[lineStart])) {
      ++lineStart;
    }
    while (lineEnd > lineStart && isTrimSpace(rawList[lineEnd - 1])) {
      --lineEnd;
    }

    size_t lineLen = lineEnd - lineStart;
    if (lineLen == cLen) {
      uint8_t diff = 0;
      for (size_t k = 0; k < cLen; ++k) {
        diff |= static_cast<uint8_t>(rawList[lineStart + k]) ^
                static_cast<uint8_t>(candidateKey[cStart + k]);
      }
      if (diff == 0) {
        found = true;
      }
    }
  }
  return found;
}

constexpr bool isAuthLockedNowCore(uint32_t nowMs, uint32_t lockedUntilMs) {
  return (lockedUntilMs != 0U) && (static_cast<int32_t>(lockedUntilMs - nowMs) > 0);
}

constexpr bool isBootHoldConfirmedCore(uint32_t elapsedMs, uint32_t thresholdMs) {
  return elapsedMs >= thresholdMs;
}

constexpr uint8_t calcBootHoldProgressCore(
    uint32_t elapsedMs,
    uint32_t thresholdMs,
    uint32_t totalHoldMs) {
  return (totalHoldMs <= thresholdMs || elapsedMs < thresholdMs) ? 0 :
         (elapsedMs >= totalHoldMs) ? 100 :
         static_cast<uint8_t>(((elapsedMs - thresholdMs) * 100ULL) / (totalHoldMs - thresholdMs));
}

constexpr bool shouldIgnoreBootSingleClickCore(bool batteryOverlayVisible, bool menuOrQrOpen) {
  return batteryOverlayVisible || menuOrQrOpen;
}

inline float calcCalibratedDividerRatioCore(uint16_t rawPinMv, uint16_t actualBatMv) {
  if (rawPinMv < 1000 || rawPinMv > 2700 || actualBatMv < 3000 || actualBatMv > 4500) {
    return 0.0f;
  }
  float ratio = static_cast<float>(actualBatMv) / static_cast<float>(rawPinMv);
  if (ratio < 1.50f || ratio > 3.00f) {
    return 0.0f;
  }
  return ratio;
}

inline uint16_t computeBatteryMvCore(uint16_t pinMv, float ratio) {
  return static_cast<uint16_t>(pinMv * ratio + 0.5f);
}

inline bool validatePfaHeaderCore(
    const uint8_t hdr[8],
    size_t totalSize,
    uint8_t &outCount,
    uint16_t &outDefDelay) {
  if (!hdr || totalSize < 20) return false;
  if (hdr[0] != 'P' || hdr[1] != 'F' || hdr[2] != 'A' || hdr[3] != '1') return false;
  uint8_t count = hdr[4];
  if (count < 1 || count > 24) return false;
  uint16_t d = static_cast<uint16_t>(hdr[5]) | (static_cast<uint16_t>(hdr[6]) << 8);
  outCount = count;
  outDefDelay = (d < 50) ? 100 : d;
  return true;
}

inline bool validatePfaFrameHeaderCore(
    const uint8_t fhdr[6],
    size_t pos,
    size_t totalSize,
    uint16_t defDelay,
    uint32_t &outSize,
    uint16_t &outDelayMs) {
  if (!fhdr || pos + 6 > totalSize) return false;
  uint16_t dMs = static_cast<uint16_t>(fhdr[0]) | (static_cast<uint16_t>(fhdr[1]) << 8);
  if (dMs < 50) dMs = defDelay;
  if (dMs > 3000) dMs = 3000;
  uint32_t fSize = static_cast<uint32_t>(fhdr[2]) |
                   (static_cast<uint32_t>(fhdr[3]) << 8) |
                   (static_cast<uint32_t>(fhdr[4]) << 16) |
                   (static_cast<uint32_t>(fhdr[5]) << 24);
  if (fSize < 64 || fSize > 90000 || pos + 6 + fSize > totalSize) return false;
  outSize = fSize;
  outDelayMs = dMs;
  return true;
}

// Compile-time invariants
static_assert(lipoMvToPercentCore(4200) == 100, "LiPo 4.20V should be 100%");
static_assert(lipoMvToPercentCore(3820) == 50, "LiPo 3.82V should be 50%");
static_assert(lipoMvToPercentCore(3200) == 0, "LiPo 3.20V should be 0%");

static_assert(isMinuteInNightWindowCore(1380, 1380, 390), "23:00 inside overnight night window");
static_assert(isMinuteInNightWindowCore(15, 1380, 390), "00:15 inside overnight night window");
static_assert(!isMinuteInNightWindowCore(390, 1380, 390), "06:30 excluded from overnight window");
static_assert(!isMinuteInNightWindowCore(300, 300, 300), "Equal start/end disables night window");

static_assert(!isRequestAuthorizedCore(false, false, true, true), "OTA blocked without paired key even on AP");
static_assert(!isRequestAuthorizedCore(false, true, true, true), "OTA blocked when no paired keys stored");
static_assert(isRequestAuthorizedCore(true, true, false, true), "OTA allowed with valid paired key");
static_assert(isRequestAuthorizedCore(false, false, true, false), "Unpaired SoftAP allows non-OTA setup");
static_assert(!isRequestAuthorizedCore(false, false, false, false), "Unpaired STA blocks unauthorized requests");
static_assert(!isRequestAuthorizedCore(true, false, true, false), "Paired mode rejects invalid key");

static_assert(!isAuthLockedNowCore(1000, 0), "Zero lockedUntil means unlocked");
static_assert(isAuthLockedNowCore(1000, 5000), "Active lock window");
static_assert(!isAuthLockedNowCore(5000, 5000), "Expired at boundary");
static_assert(isAuthLockedNowCore(0xFFFFFFF0U, 0x00000020U), "Wrap-around lock window active");

static_assert(!isBootHoldConfirmedCore(399, 400), "399ms is still a click");
static_assert(isBootHoldConfirmedCore(400, 400), "400ms confirms hold");
static_assert(calcBootHoldProgressCore(0, 400, 3000) == 0, "0ms -> 0%");
static_assert(calcBootHoldProgressCore(399, 400, 3000) == 0, "399ms -> 0%");
static_assert(calcBootHoldProgressCore(400, 400, 3000) == 0, "400ms -> 0%");
static_assert(calcBootHoldProgressCore(1700, 400, 3000) == 50, "Midpoint 1700ms -> 50%");
static_assert(calcBootHoldProgressCore(3000, 400, 3000) == 100, "3000ms -> 100%");
static_assert(calcBootHoldProgressCore(3500, 400, 3000) == 100, "Clamped >3000ms -> 100%");
static_assert(calcBootHoldProgressCore(1000, 3000, 3000) == 0, "Invalid range safe");

static_assert(shouldIgnoreBootSingleClickCore(true, false), "Lock single click while battery popup visible");
static_assert(shouldIgnoreBootSingleClickCore(false, true), "Ignore battery single click in menu/QR");
static_assert(!shouldIgnoreBootSingleClickCore(false, false), "Allow single click on idle photo");
