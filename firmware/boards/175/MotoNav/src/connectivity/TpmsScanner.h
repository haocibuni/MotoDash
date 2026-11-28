#pragma once
#define MOTONAV_TPMS_SCANNER 1
#include "../../TpmsMonitor.h"

// Passive BLE TPMS scanner (non-blocking, yields to map bulk transfers).
TpmsMonitor tpms;
String pendingTpmsStatus;
String pendingTpmsFound;
volatile bool tpmsHomeDirty = false;
bool tpmsDiscoverActive = false;
uint32_t tpmsDiscoverUntil = 0;

void tpmsInit() {
  Preferences pr;
  if (pr.begin("tpms", true)) {
    String f = pr.getString("front", "");
    String r = pr.getString("rear", "");
    if (f.length()) tpms.setFrontMac(f.c_str());
    if (r.length()) tpms.setRearMac(r.c_str());
    float lo = pr.getFloat("low", 1.80f);
    float hi = pr.getFloat("high", 3.20f);
    if (lo >= 0.5f && lo < hi && hi <= 6.0f) { tpms.lowBar = lo; tpms.highBar = hi; }
    int ht = pr.getInt("htemp", 65);
    if (ht >= 40 && ht <= 110) tpms.highTempC = ht;
    tpms.usePsi = pr.getBool("psi", false);
    pr.end();
  }
}

void tpmsSaveConfig() {
  Preferences pr;
  if (!pr.begin("tpms", false)) return;
  pr.putString("front", tpms.frontMac);
  pr.putString("rear", tpms.rearMac);
  pr.putFloat("low", tpms.lowBar);
  pr.putFloat("high", tpms.highBar);
  pr.putInt("htemp", tpms.highTempC);
  pr.putBool("psi", tpms.usePsi);
  pr.end();
}

void tpmsQueueStatus() {
  char buf[48];
  tpms.formatStatus(millis(), buf, sizeof(buf));
  pendingTpmsStatus = buf;
}

void drawHomeTpms() {
  const uint32_t now = millis();
  const bool fFresh = tpms.isFresh(tpms.front, now);
  const bool rFresh = tpms.isFresh(tpms.rear, now);
  if (!fFresh && !rFresh && !tpms.hasBinding()) return;
  auto drawPill = [&](int cx, const char *tag, const TpmsMonitor::Reading &r, bool fresh) {
    const bool alert = tpms.isAlert(r, now);
    const uint16_t border = alert ? C_RED : DIAL_BORDER;
    const uint16_t ink = alert ? C_ORANGE : (fresh ? 0x67DC : DIAL_MUTED);
    gfx->fillRoundRect(cx - 46, 316, 92, 25, 12, DIAL_PANEL);
    gfx->drawRoundRect(cx - 46, 316, 92, 25, 12, border);
    char label[16];
    if (fresh) {
      if (tpms.usePsi) snprintf(label, sizeof(label), "%s %.0f", tag, TpmsMonitor::barToPsi(r.bar));
      else snprintf(label, sizeof(label), "%s %.2f", tag, r.bar);
    } else snprintf(label, sizeof(label), "%s --", tag);
    printCentered(label, cx, 321, 2, ink);
  };
  if (fFresh || tpms.frontMac[0]) drawPill(CX - 115, "F", tpms.front, fFresh);
  if (rFresh || tpms.rearMac[0]) drawPill(CX + 115, "R", tpms.rear, rFresh);
}

#if defined(CONFIG_NIMBLE_ENABLED)
static volatile bool tpmsScanRunning = false;

class TpmsScanCB : public BLEAdvertisedDeviceCallbacks {
  void onResult(BLEAdvertisedDevice advertisedDevice) override {
    if (!advertisedDevice.haveManufacturerData()) return;
    const String raw = advertisedDevice.getManufacturerData();
    if (raw.length() < 16 || raw.length() > 18) return;
    bool boundUpdated = false;
    const uint32_t now = millis();
    const String addr = advertisedDevice.getAddress().toString();
    if (tpms.onAdvertisement(addr.c_str(), reinterpret_cast<const uint8_t *>(raw.c_str()),
                             raw.length(), now, &boundUpdated)) {
      if (boundUpdated) {
        tpmsQueueStatus();
        tpmsHomeDirty = true;
      }
      if (tpmsDiscoverActive) {
        char norm[18];
        if (TpmsMonitor::normalizeMac(addr.c_str(), norm)) {
          float bar = 0; int temp = 0, bat = -1; bool alarm = false;
          if (TpmsMonitor::decodeManufacturerData(reinterpret_cast<const uint8_t *>(raw.c_str()),
                                                  raw.length(), bar, temp, bat, alarm)) {
            char msg[64];
            snprintf(msg, sizeof(msg), "TPMS_FOUND,%s,%d,%d,%d",
                     norm, (int)lroundf(bar * 100.0f), temp, bat);
            pendingTpmsFound = msg;
          }
        }
      }
    }
  }
};

static TpmsScanCB *tpmsScanCB = nullptr;

static void tpmsScanComplete(BLEScanResults) {
  tpmsScanRunning = false;
  if (BLEScan *scan = BLEDevice::getScan()) scan->clearResults();
}
#endif

void tpmsTick() {
  if (tpmsHomeDirty) {
    tpmsHomeDirty = false;
    if (onWaitScreen && !sliding && page == 0 && !inNav) drawWaiting(waitSt);
  }
#if defined(CONFIG_NIMBLE_ENABLED)
  const uint32_t now = millis();
  if (tpmsDiscoverActive && (int32_t)(now - tpmsDiscoverUntil) >= 0) {
    tpmsDiscoverActive = false;
  }
  if (!tpmsDiscoverActive && !tpms.hasBinding()) return;
  if (tpmsScanRunning || pairOn || callOn || powerOffPending) return;
  if (TpmsMonitor::shouldYieldScan(tpmsDiscoverActive, activeBulkMask != 0, lastBulkActivityMs, now)) return;
  static uint32_t lastScanAt = 0;
  const uint32_t interval = tpmsDiscoverActive ? 2500UL : 15000UL;
  if (lastScanAt && now - lastScanAt < interval) return;
  BLEScan *scan = BLEDevice::getScan();
  if (!scan) return;
  if (!tpmsScanCB) {
    tpmsScanCB = new TpmsScanCB();
    scan->setAdvertisedDeviceCallbacks(tpmsScanCB, true);
    scan->setActiveScan(false); // passive listen only: zero interference with iPhone BLE link
    scan->setInterval(120);
    scan->setWindow(40);
  }
  lastScanAt = now;
  tpmsScanRunning = true;
  if (!scan->start(tpmsDiscoverActive ? 2 : 1, tpmsScanComplete, false)) {
    tpmsScanRunning = false;
  }
#endif
}
