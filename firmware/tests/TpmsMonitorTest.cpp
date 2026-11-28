#include "../boards/175/MotoNav/TpmsMonitor.h"
#include <cassert>
#include <cmath>
#include <cstdio>
#include <cstring>

int main() {
  TpmsMonitor m;
  assert(!m.hasBinding());
  assert(m.setFrontMac("aa:bb:cc:11:22:33"));
  assert(m.setRearMac("dd-ee-ff-44-55-66"));
  assert(m.hasBinding());
  assert(std::strcmp(m.frontMac, "AA:BB:CC:11:22:33") == 0);
  assert(std::strcmp(m.rearMac, "DD:EE:FF:44:55:66") == 0);

  // Sysgration / TPMSII 18-byte manufacturer packet: 2.25 Bar (225000 Pa), 28.5 C (2850), 92% bat, alarm=0
  const uint8_t pktFront[18] = {
    0x00, 0x01, // company id
    0xAA, 0xBB, 0xCC, 0x11, 0x22, 0x33,
    0xE8, 0x6E, 0x03, 0x00, // 225000 Pa LE
    0x22, 0x0B, 0x00, 0x00, // 2850 = 28.50 C LE
    92, 0
  };
  bool bound = false;
  assert(m.onAdvertisement("aa:bb:cc:11:22:33", pktFront, sizeof(pktFront), 1000, &bound));
  assert(bound);
  assert(m.isFresh(m.front, 1000));
  assert(fabsf(m.front.bar - 2.25f) < 0.01f);
  assert(m.front.tempC == 29);
  assert(m.front.battery == 92);
  assert(!m.isAlert(m.front, 1000));

  // Low pressure rear tire: 1.50 Bar (150000 Pa) -> alert
  const uint8_t pktRear[18] = {
    0x00, 0x01,
    0xDD, 0xEE, 0xFF, 0x44, 0x55, 0x66,
    0xF0, 0x49, 0x02, 0x00, // 150000 Pa LE
    0x98, 0x08, 0x00, 0x00, // 2200 = 22.00 C LE
    80, 0
  };
  assert(m.onAdvertisement("dd:ee:ff:44:55:66", pktRear, sizeof(pktRear), 2000, &bound));
  assert(bound);
  assert(fabsf(m.rear.bar - 1.50f) < 0.01f);
  assert(m.isAlert(m.rear, 2000));

  char status[64];
  m.formatStatus(2500, status, sizeof(status));
  assert(std::strcmp(status, "TPMS,225,29,92,150,22,80") == 0);

  // Stale check after 5 minutes
  assert(!m.isFresh(m.front, 400000));

  // High-temperature alert check (normal pressure 2.30 Bar, temp 68 C >= 65 C)
  const uint8_t pktHot[18] = {
    0x00, 0x01,
    0xAA, 0xBB, 0xCC, 0x11, 0x22, 0x33,
    0x70, 0x82, 0x03, 0x00, // 230000 Pa LE = 2.30 Bar
    0x90, 0x1A, 0x00, 0x00, // 6800 = 68.00 C LE
    90, 0
  };
  assert(m.onAdvertisement("aa:bb:cc:11:22:33", pktHot, sizeof(pktHot), 500000, &bound));
  assert(bound);
  assert(m.front.tempC == 68);
  assert(m.isAlert(m.front, 500000));
  assert(fabsf(TpmsMonitor::barToPsi(2.0f) - 29.00754f) < 0.01f);

  // Bulk transfer yield policy
  assert(TpmsMonitor::shouldYieldScan(false, true, 0, 10000));
  assert(TpmsMonitor::shouldYieldScan(false, false, 9500, 10000));
  assert(!TpmsMonitor::shouldYieldScan(false, false, 7000, 10000));
  assert(!TpmsMonitor::shouldYieldScan(false, false, 0, 10000));
  assert(!TpmsMonitor::shouldYieldScan(true, true, 9999, 10000));

  std::puts("PASS: TPMS MAC binding, Sysgration decode, low-pressure & overheat alerts, bulk yield, status format, staleness");
  return 0;
}
