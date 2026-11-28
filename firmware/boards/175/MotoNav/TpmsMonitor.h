#pragma once
#include <cctype>
#include <cmath>
#include <cstdio>
#include <cstring>
#include <stdint.h>

// Host-testable passive BLE TPMS decoder and state store for front & rear motorcycle tires.
class TpmsMonitor {
public:
  struct Reading {
    bool valid = false;
    float bar = 0.0f;      // tire pressure in Bar (e.g. 2.25)
    int tempC = 0;         // temperature in Celsius
    int battery = -1;      // 0..100, -1 if unknown
    bool sensorAlarm = false;
    uint32_t updatedAt = 0;
  };

  struct Discovered {
    char mac[18]{};
    float bar = 0.0f;
    int tempC = 0;
    int battery = -1;
    uint32_t seenAt = 0;
  };

  static constexpr uint32_t FRESH_WINDOW_MS = 300000UL; // 5 minutes
  static constexpr uint32_t BULK_YIELD_COOLDOWN_MS = 2000UL; // yield BLE scan after bulk activity
  static constexpr int MAX_DISCOVERED = 6;

  char frontMac[18]{};
  char rearMac[18]{};
  float lowBar = 1.80f;
  float highBar = 3.20f;
  int highTempC = 65;        // tire overheat alert threshold (Celsius)
  bool usePsi = false;       // optional PSI display unit
  Reading front{};
  Reading rear{};
  Discovered discovered[MAX_DISCOVERED]{};
  int discoveredCount = 0;

  static bool normalizeMac(const char *in, char out[18]) {
    if (!in) return false;
    char hex[13]{};
    int n = 0;
    for (const char *p = in; *p && n < 12; ++p) {
      if (std::isxdigit(static_cast<unsigned char>(*p)))
        hex[n++] = static_cast<char>(std::toupper(static_cast<unsigned char>(*p)));
    }
    if (n != 12) return false;
    std::snprintf(out, 18, "%c%c:%c%c:%c%c:%c%c:%c%c:%c%c",
                  hex[0], hex[1], hex[2], hex[3], hex[4], hex[5],
                  hex[6], hex[7], hex[8], hex[9], hex[10], hex[11]);
    return true;
  }

  bool setFrontMac(const char *mac) {
    if (!mac || !*mac) { frontMac[0] = 0; front = {}; return true; }
    char norm[18];
    if (!normalizeMac(mac, norm)) return false;
    std::memcpy(frontMac, norm, 18);
    return true;
  }

  bool setRearMac(const char *mac) {
    if (!mac || !*mac) { rearMac[0] = 0; rear = {}; return true; }
    char norm[18];
    if (!normalizeMac(mac, norm)) return false;
    std::memcpy(rearMac, norm, 18);
    return true;
  }

  void clearBindings() {
    frontMac[0] = 0; rearMac[0] = 0;
    front = {}; rear = {};
  }

  bool hasBinding() const { return frontMac[0] != 0 || rearMac[0] != 0; }

  bool isFresh(const Reading &r, uint32_t now) const {
    return r.valid && (uint32_t)(now - r.updatedAt) <= FRESH_WINDOW_MS;
  }

  bool isAlert(const Reading &r, uint32_t now) const {
    if (!isFresh(r, now)) return false;
    return r.sensorAlarm || r.bar < lowBar || r.bar > highBar || r.tempC >= highTempC;
  }

  static float barToPsi(float bar) {
    return bar * 14.50377f;
  }

  // Yield passive BLE scanning while map/bitmap bulk transfers are in flight or cooling down,
  // unless the user explicitly initiated a short discovery scan.
  static bool shouldYieldScan(bool discoverActive, bool bulkInFlight,
                              uint32_t lastBulkActivityMs, uint32_t now,
                              uint32_t cooldownMs = BULK_YIELD_COOLDOWN_MS) {
    if (discoverActive) return false;
    if (bulkInFlight) return true;
    if (lastBulkActivityMs != 0 && (uint32_t)(now - lastBulkActivityMs) < cooldownMs) return true;
    return false;
  }

  // Decode standard Chinese aftermarket BLE TPMS manufacturer data (0xFF AD field):
  // Format A (Sysgration / TPMSII / DJ6, 18 bytes):
  //   [0..1] company id 0x0100 (LE: 0x00,0x01) or 0x00AC
  //   [2..7] sensor id/mac
  //   [8..11] int32 LE pressure in Pa (100000 Pa = 1.00 Bar)
  //   [12..15] int32 LE temperature in 0.01 C
  //   [16] battery % (0..100)
  //   [17] alarm flag (0=ok, nonzero=leak/low)
  // Format B (16 bytes without 2-byte company header, some stacks strip company ID):
  //   [0..5] sensor id, [6..9] pressure Pa, [10..13] temp 0.01C, [14] bat, [15] alarm
  static bool decodeManufacturerData(const uint8_t *data, size_t len,
                                     float &barOut, int &tempOut, int &batOut, bool &alarmOut) {
    if (!data) return false;
    size_t offset = 0;
    if (len == 18 && ((data[0] == 0x00 && data[1] == 0x01) ||
                      (data[0] == 0x01 && data[1] == 0x00) ||
                      (data[0] == 0xAC && data[1] == 0x00))) {
      offset = 2;
    } else if (len == 16) {
      offset = 0;
    } else {
      return false;
    }
    auto readI32LE = [&](size_t i) -> int32_t {
      return static_cast<int32_t>(
          static_cast<uint32_t>(data[i]) |
          (static_cast<uint32_t>(data[i + 1]) << 8) |
          (static_cast<uint32_t>(data[i + 2]) << 16) |
          (static_cast<uint32_t>(data[i + 3]) << 24));
    };
    const int32_t pa = readI32LE(offset + 6);
    const int32_t tempCent = readI32LE(offset + 10);
    const uint8_t bat = data[offset + 14];
    const uint8_t alarm = data[offset + 15];
    if (pa < 0 || pa > 1200000) return false;         // 0..12 Bar sanity bound
    if (tempCent < -4000 || tempCent > 12500) return false; // -40..125 C sanity bound
    if (bat > 100 && bat != 0xFF) return false;
    barOut = pa / 100000.0f;
    tempOut = (int)lroundf(tempCent / 100.0f);
    batOut = bat <= 100 ? (int)bat : -1;
    alarmOut = alarm != 0;
    return true;
  }

  // Returns true if this packet updated a bound wheel or a newly discovered sensor.
  bool onAdvertisement(const char *rawMac, const uint8_t *mfgData, size_t len, uint32_t now,
                       bool *boundUpdated = nullptr) {
    if (boundUpdated) *boundUpdated = false;
    char mac[18];
    if (!normalizeMac(rawMac, mac)) return false;
    float bar = 0.0f; int tempC = 0, bat = -1; bool alarm = false;
    if (!decodeManufacturerData(mfgData, len, bar, tempC, bat, alarm)) return false;

    // Record into discovery table
    int idx = -1;
    for (int i = 0; i < discoveredCount; ++i) {
      if (std::strcmp(discovered[i].mac, mac) == 0) { idx = i; break; }
    }
    if (idx < 0) {
      if (discoveredCount < MAX_DISCOVERED) idx = discoveredCount++;
      else {
        idx = 0;
        for (int i = 1; i < MAX_DISCOVERED; ++i)
          if (discovered[i].seenAt < discovered[idx].seenAt) idx = i;
      }
      std::memcpy(discovered[idx].mac, mac, 18);
    }
    discovered[idx].bar = bar;
    discovered[idx].tempC = tempC;
    discovered[idx].battery = bat;
    discovered[idx].seenAt = now;

    bool matched = false;
    if (frontMac[0] && std::strcmp(frontMac, mac) == 0) {
      front = {true, bar, tempC, bat, alarm, now};
      matched = true;
    }
    if (rearMac[0] && std::strcmp(rearMac, mac) == 0) {
      rear = {true, bar, tempC, bat, alarm, now};
      matched = true;
    }
    if (boundUpdated) *boundUpdated = matched;
    return true;
  }

  void setSimulated(float fBar, int fTemp, float rBar, int rTemp, uint32_t now) {
    front = {fBar > 0, fBar, fTemp, 95, false, now};
    rear = {rBar > 0, rBar, rTemp, 95, false, now};
  }

  // Format BLE notification payload: TPMS,<fBarx100>,<fTemp>,<fBat>,<rBarx100>,<rTemp>,<rBat>
  void formatStatus(uint32_t now, char *buf, size_t cap) const {
    const int fb = isFresh(front, now) ? (int)lroundf(front.bar * 100.0f) : -1;
    const int ft = isFresh(front, now) ? front.tempC : -99;
    const int fbat = isFresh(front, now) ? front.battery : -1;
    const int rb = isFresh(rear, now) ? (int)lroundf(rear.bar * 100.0f) : -1;
    const int rt = isFresh(rear, now) ? rear.tempC : -99;
    const int rbat = isFresh(rear, now) ? rear.battery : -1;
    std::snprintf(buf, cap, "TPMS,%d,%d,%d,%d,%d,%d", fb, ft, fbat, rb, rt, rbat);
  }
};
