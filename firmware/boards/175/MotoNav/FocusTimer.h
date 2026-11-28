#pragma once
#include <stdint.h>

// Uses monotonic time, so phone clock corrections never change a focus session.
class FocusTimer {
public:
  static constexpr uint32_t focusMs = 25UL * 60 * 1000;
  static constexpr uint32_t breakMs = 5UL * 60 * 1000;
  bool resting = false, running = false, completed = false;
  uint16_t sessions = 0;
  uint32_t remainingMs = focusMs;

  uint32_t duration() const { return resting ? breakMs : focusMs; }
  void tick(uint32_t now) {
    if (!running) return;
    const uint32_t elapsed = now - lastAt;
    lastAt = now;
    if (elapsed < remainingMs) { remainingMs -= elapsed; return; }
    remainingMs = 0; running = false; completed = true;
    if (!resting && sessions < 9999) ++sessions;
  }
  void toggle(uint32_t now) {
    tick(now);
    if (completed) {
      resting = !resting;
      remainingMs = duration();
      completed = false;
    }
    running = !running;
    lastAt = now;
  }
  void reset() {
    resting = running = completed = false;
    remainingMs = focusMs;
  }
  bool keepAwake() const { return running || completed; }
private:
  uint32_t lastAt = 0;
};
