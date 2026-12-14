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
      bool eq = true;
      for (size_t k = 0; k < cLen; ++k) {
        if (rawList[lineStart + k] != candidateKey[cStart + k]) {
          eq = false;
          break;
        }
      }
      if (eq) return true;
    }
  }
  return false;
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
