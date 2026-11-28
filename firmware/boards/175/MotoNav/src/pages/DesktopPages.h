#pragma once
#include "../../FocusTimer.h"

FocusTimer focusTimer;
static uint32_t focusReactAt = 0;
static bool focusReact = false;

void desktopInit() {}
void desktopSave() {}

// The focus timer uses the same canvas; no additional framebuffer is allocated.
void drawDesktopFocus() {
  onWaitScreen = false; frameIsMap = false;
  const uint32_t now = millis();
  const bool happy = focusTimer.completed || (focusReact && now - focusReactAt < 2200);
  const bool blink = now % 4800 < 180;
  const uint16_t accent = focusTimer.resting ? 0x67DC : 0xFC6D;
  drawDialBackground(0, 0, LCD_WIDTH, LCD_HEIGHT);
  printCentered(focusTimer.resting ? "TAKE A BREAK" : "FOCUS BUDDY", CX, 48, 2, accent);
  char sessions[32];
  snprintf(sessions, sizeof(sessions), "SESSIONS %u", focusTimer.sessions);
  printCentered(sessions, CX, 78, 2, DIAL_MUTED);
  const float progress = 1.0f - (float)focusTimer.remainingMs / focusTimer.duration();
  for (int i = 0; i <= 300; i += 3) {
    const float a = (120 + i) * PI / 180.0f;
    aaDisc(CX + cosf(a) * 132, 236 + sinf(a) * 132, 3,
           i <= progress * 300 ? accent : DIAL_BORDER);
  }
  const int look = focusTimer.running ? 0 : (int)(sinf(now / 2200.0f) * 5);
  for (int sign : {-1, 1}) {
    const int x = CX + sign * 41 + look;
    if (happy) {
      wxLine(x - 16, 184, x, 174, 6, accent);
      wxLine(x, 174, x + 16, 184, 6, accent);
    } else if (blink) gfx->fillRoundRect(x - 16, 182, 32, 6, 3, accent);
    else {
      gfx->fillRoundRect(x - 16, 158, 32, 45, 15, accent);
      aaDisc(x - 5, 168, 5, C_WHITE);
    }
  }
  const uint32_t sec = (focusTimer.remainingMs + 999) / 1000;
  char countdown[12];
  snprintf(countdown, sizeof(countdown), "%02lu:%02lu", (unsigned long)(sec / 60), (unsigned long)(sec % 60));
  printCentered(countdown, CX, 222, 6, C_WHITE);
  const char *message = focusTimer.completed ? (focusTimer.resting ? "READY FOR NEXT?" : "NICE WORK!") :
      focusTimer.running ? (focusTimer.resting ? "BREATHE AND RELAX" : "ONE THING AT A TIME") :
      focusTimer.remainingMs < focusTimer.duration() ? "PAUSED" : "25 MIN FOCUS / 5 MIN REST";
  printCentered(message, CX, 287, 1, DIAL_MUTED);
  const char *action = focusTimer.completed ? (focusTimer.resting ? "FOCUS" : "BREAK") :
      focusTimer.running ? "PAUSE" : focusTimer.remainingMs < focusTimer.duration() ? "RESUME" : "START";
  for (int i = 0; i < 2; ++i) {
    const int x = CX + (i ? 68 : -68);
    gfx->fillRoundRect(x - 58, 371, 116, 42, 15, i ? DIAL_PANEL : accent);
    printCentered(i ? "RESET" : action, x, 384, 2, i ? DIAL_MUTED : C_WHITE);
  }
  drawPageDots(); needFlush = true;
}

void desktopTap(int x, int y) {
  if (sliding || callOn || pairOn || fxOn) return;
  if (page != FixedPageLayout::focusPage) return;
  float dx = x - CX, dy = y - CX;
  touchVectorToCanvas(dx, dy);
  x = lroundf(CX + dx); y = lroundf(CX + dy);
  const uint32_t now = millis();
  if (y >= 371 && y <= 413 && abs(x - (CX - 68)) <= 58) focusTimer.toggle(now);
  else if (y >= 371 && y <= 413 && abs(x - (CX + 68)) <= 58) focusTimer.reset();
  else if (x >= CX - 95 && x <= CX + 95 && y >= 130 && y <= 215) {
    focusReact = true; focusReactAt = now;
  }
}

void desktopTick() {
  const uint32_t now = millis();
  focusTimer.tick(now);
  if (sliding || callOn || pairOn || fxOn) return;
  if (page != FixedPageLayout::focusPage) return;
  static uint32_t lastDraw = 0;
  if (now - lastDraw < 100) return;
  lastDraw = now;
  drawDesktopFocus();
}
