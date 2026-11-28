#pragma once

constexpr int BOOT_PAGE_PIN = 0;
constexpr uint8_t PWR_IRQ_ENABLE = 0x41;
constexpr uint8_t PWR_IRQ_STATUS = 0x49;
constexpr uint8_t PWR_SHORT_PRESS = 1 << 3;

static bool bootRawDown = false, bootStableDown = false, bootPressStarted = false;
static bool powerKeyReady = false;
static uint32_t bootChangedAt = 0, bootPressedAt = 0, powerPollAt = 0;

void pageButtonsInit() {
  pinMode(BOOT_PAGE_PIN, INPUT_PULLUP);
  bootStableDown = bootRawDown = digitalRead(BOOT_PAGE_PIN) == LOW;
  if (pmuRead(0x03) == 0x4A && pmuWrite(PWR_IRQ_STATUS, PWR_SHORT_PRESS)) {
    pmuSetBit(PWR_IRQ_ENABLE, 3);
    const int enabled = pmuRead(PWR_IRQ_ENABLE);
    powerKeyReady = enabled >= 0 && (enabled & PWR_SHORT_PRESS);
  }
  Serial.printf("Page keys: BOOT ready, PWR %s\n", powerKeyReady ? "ready" : "unavailable");
}

static bool bootShortPress(uint32_t now) {
  const bool down = digitalRead(BOOT_PAGE_PIN) == LOW;
  if (down != bootRawDown) {
    bootRawDown = down;
    bootChangedAt = now;
  }
  if (down == bootStableDown || now - bootChangedAt < 25) return false;
  bootStableDown = down;
  if (down) {
    bootPressedAt = now;
    bootPressStarted = true;
    return false;
  }
  const bool shortPress = bootPressStarted && now - bootPressedAt < 650;
  bootPressStarted = false;
  return shortPress;
}

static bool powerShortPress(uint32_t now) {
  if (!powerKeyReady || now - powerPollAt < 40) return false;
  powerPollAt = now;
  const int status = pmuRead(PWR_IRQ_STATUS);
  // The status register is write-one-to-clear. Acknowledge only the short-press bit.
  return status >= 0 && (status & PWR_SHORT_PRESS) && pmuWrite(PWR_IRQ_STATUS, PWR_SHORT_PRESS);
}

void pageButtonsTick() {
  const uint32_t now = millis();
  const bool vertical = bootShortPress(now);
  const bool horizontal = powerShortPress(now);
  if (!horizontal && !vertical) return;
  idlePowerOffReset(&idlePowerOffTimer, now);
  if (touchDown || dragging || sliding || callOn || pairOn || pairReq || fxOn) return;
  if (switchPageWithButton(horizontal))
    Serial.printf("Page key %s: page=%d detail=%d\n", horizontal ? "PWR" : "BOOT", page, wxDetail);
}
