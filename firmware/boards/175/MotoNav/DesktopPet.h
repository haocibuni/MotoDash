#pragma once
#include <stdint.h>

// Small offline companion. No wall-clock dependency: phone time corrections cannot age it.
class DesktopPet {
public:
  enum Action { Feed, Play, Sleep, Pet };
  uint8_t food = 80, joy = 80, energy = 80;
  uint16_t care = 0;
  bool sleeping = false;
  void start(uint32_t now) { lastMinute = now; }
  bool tick(uint32_t now) {
    const uint32_t minutes = (uint32_t)(now - lastMinute) / 60000;
    if (!minutes) return false;
    lastMinute += minutes * 60000;
    for (uint32_t i = 0; i < minutes; ++i) {
      ++ageMinutes;
      if (ageMinutes % 10 == 0 && food) --food;
      if (ageMinutes % 15 == 0 && joy) --joy;
      if (sleeping) energy = add(energy, 3);
      else if (ageMinutes % 5 == 0 && energy) --energy;
    }
    return true;
  }
  bool act(Action action, uint32_t now) {
    if (acted && (uint32_t)(now - lastAction) < 1500) return false;
    if (action != Sleep && sleeping) return false;
    if (action == Play && (energy < 10 || food < 5)) return false;
    if (action == Feed && food == 100) return false;
    if (action == Feed) food = add(food, 15);
    if (action == Play) { joy = add(joy, 12); energy -= 8; food -= 3; }
    if (action == Sleep) sleeping = !sleeping;
    if (action == Pet) joy = add(joy, 3);
    if (action != Sleep && care < 9999) ++care;
    acted = true; lastAction = now;
    return true;
  }
  int level() const { return 1 + care / 20; }
  void sanitize() {
    if (food > 100) food = 80;
    if (joy > 100) joy = 80;
    if (energy > 100) energy = 80;
    if (care > 9999) care = 0;
  }
private:
  uint32_t lastMinute = 0, ageMinutes = 0, lastAction = 0;
  bool acted = false;
  static uint8_t add(uint8_t n, int amount) { return n + amount > 100 ? 100 : n + amount; }
};
