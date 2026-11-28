#pragma once
// Honda NWG150 themed home screen for the 1.75-inch round AMOLED.

#define WAIT_READY  0
#define WAIT_NOLINK 1
#define WAIT_LOST   2

#include "../../resources/HondaNWGPixel.h"
#include "../../HomeClock.h"

HomeClock homeClock;
char homeClockTime[6] = {};
char homeClockDate[11] = {};
bool onWaitScreen = false;
bool sliding = false;
int waitSt = WAIT_NOLINK;
#include "../../FixedPageLayout.h"
int page = 0;                               // Stable IDs: home=0, weather=1, music=2, gauge=3, clock=4, pet=5, focus=6
int wxDetail = 0;
unsigned long pageAt = 0;
void drawHomeWeather();
void drawGaugePage();

constexpr uint16_t DIAL_PANEL = 0x1108;
constexpr uint16_t DIAL_BORDER = 0x29EC;
constexpr uint16_t DIAL_MUTED = 0x9CFA;
constexpr uint16_t DIAL_ACCENT = 0xC289;

uint16_t dialBackgroundAt(int y) {
  const int light = (LCD_HEIGHT - 1 - y) * 7 / (LCD_HEIGHT - 1);
  return ((1 + light / 5) << 11) | ((2 + light) << 5) | (3 + light);
}

void drawDialBackground(int x, int y, int w, int h) {
  for (int row = y; row < y + h; ++row)
    gfx->drawFastHLine(x, row, w, dialBackgroundAt(row));
}

static inline uint8_t hondaNwgPixel(int x, int y) {
  const uint8_t b = HONDA_NWG_PIXELS[y * (HONDA_NWG_W / 2) + (x >> 1)];
  return (x & 1) ? (b & 0x0F) : (b >> 4);
}

void drawHondaNwgSprite(int x0, int y0, int scale) {
  for (int y = 0; y < HONDA_NWG_H; ++y) {
    for (int x = 0; x < HONDA_NWG_W; ++x) {
      const uint8_t p = hondaNwgPixel(x, y);
      if (p) gfx->fillRect(x0 + x * scale, y0 + y * scale, scale, scale, HONDA_NWG_PALETTE[p]);
    }
  }
}

void drawHomeBezel() {
  constexpr int outerRadius = 225;
  for (int i = 0; i < 60; ++i) {
    const float a = (i * 6 - 90) * PI / 180.0f;
    const bool major = i % 5 == 0;
    const int innerRadius = outerRadius - (major ? 9 : 4);
    const uint16_t color = major ? (i <= 5 || i >= 55 ? DIAL_ACCENT : 0x6B95) : DIAL_BORDER;
    const float x = cosf(a), y = sinf(a);
    gfx->drawLine(CX + lroundf(x * innerRadius), CX + lroundf(y * innerRadius),
                  CX + lroundf(x * outerRadius), CX + lroundf(y * outerRadius), color);
  }
}

void drawHomeHero() {
  drawDialBackground(0, 0, LCD_WIDTH, LCD_HEIGHT);
  // Low red light behind the scooter, fading into the blue dial.
  constexpr int haloY = 235;
  for (int radius = 12; radius > 0; --radius) {
    const int ry = radius * 7, rx = radius * 17;
    for (int dy = -ry; dy <= ry; ++dy) {
      const int y = haloY + dy;
      const int half = (int)(rx * sqrtf(1.0f - (float)(dy * dy) / (ry * ry)));
      const uint16_t color = blend565(dialBackgroundAt(y), 0x6809, (13 - radius) * 7);
      gfx->drawFastHLine(CX - half, y, 2 * half + 1, color);
    }
  }
  drawHomeBezel();
  printCentered("HONDA", CX, 166, 13, 0x598B);
  drawHondaNwgSprite(CX - (HONDA_NWG_W * 3) / 2, 151, 3);
}

// Update only the clock region as the phone-synced time advances.
void drawHomeClock(bool force = false) {
  if (!onWaitScreen || sliding || page != 0 || inNav) return;
  static int64_t drawnMinute = -2;
  const uint32_t now = millis();
  const int64_t minute = homeClock.minuteKey(now);
  if (!force && minute == drawnMinute) return;
  char time[6], date[11];
  const bool valid = homeClock.format(now, time, date);
  drawnMinute = minute;
  if (!force && strcmp(time, homeClockTime) == 0 && strcmp(date, homeClockDate) == 0) return;
  memcpy(homeClockTime, time, sizeof(time));
  memcpy(homeClockDate, date, sizeof(date));
  drawDialBackground(CX - 60, 48, 120, 16);
  drawDialBackground(CX - 135, 70, 270, 72);
  printCentered(date, CX, 48, 2, DIAL_MUTED);
  printCentered(time, CX, 70, 9, valid ? C_WHITE : DIAL_MUTED);
  needFlush = true;
}

void drawPageDots() {
  if (page == 0 && inNav) return;
  constexpr uint16_t inactive = 0x4208;
  constexpr int sideX = LCD_WIDTH - 28;
  if (FixedPageLayout::horizontalIndex(page) >= 0) {
    for (int i = 0; i < FixedPageLayout::horizontalCount; i++)
      aaDisc(CX + (2 * i - FixedPageLayout::horizontalCount + 1) * 10, 444, 4, page == FixedPageLayout::horizontalPages[i] ? C_WHITE : inactive);
  }
  if (page == 0 || page == FixedPageLayout::gaugePage) {
    const int vertical[] = {FixedPageLayout::gaugePage, 0};
    for (int i = 0; i < 2; ++i)
      aaDisc(sideX, CX + (2 * i - 1) * 10, 3, page == vertical[i] ? C_WHITE : inactive);
  }
  if (page == 1) for (int i = 0; i < 3; i++)
    aaDisc(sideX, CX + (i - 1) * 18, 3,
      i == FixedPageLayout::weatherRow(wxDetail) ? C_WHITE : inactive);
}

void drawHomeTpms();

void drawWaiting(int st) {
  waitSt = st;
  if (sliding) return;
  if (page == 2) { onWaitScreen = false; musicDirty = true; return; }
  if (page == 1) { onWaitScreen = false; wxDirty = true; return; }
  if (page == FixedPageLayout::gaugePage || page == FixedPageLayout::clockPage ||
      page == FixedPageLayout::petPage || page == FixedPageLayout::focusPage) { onWaitScreen = false; return; }
  onWaitScreen = true;
  frameIsMap = false;
  drawHomeHero();
  drawHomeClock(true);
  const char *status = st == WAIT_READY ? "READY" : st == WAIT_NOLINK ? "NO LINK" : "LINK LOST";
  const uint16_t statusColor = st == WAIT_READY ? 0x6EAB : st == WAIT_NOLINK ? DIAL_MUTED : C_RED;
  if (st == WAIT_LOST) drawRedRing();
  gfx->fillRoundRect(CX - 59, 316, 118, 25, 12, DIAL_PANEL);
  printCentered(status, CX, 321, 2, statusColor);
#ifdef ARDUINO
  drawHomeTpms();
#endif
  drawHomeWeather();
  gfx->fillRoundRect(CX - 20, 17, 100, 27, 12, DIAL_PANEL);
  drawStatus(DIAL_PANEL);
  drawPageDots();
  needFlush = true;
}
