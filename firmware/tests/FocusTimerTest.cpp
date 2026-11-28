#include <cassert>
#include <cstdio>
#include "../boards/175/MotoNav/FocusTimer.h"
int main() {
  FocusTimer timer;
  assert(timer.remainingMs==1500000 && !timer.keepAwake());
  timer.toggle(100);
  timer.tick(60100);
  assert(timer.remainingMs==1440000 && timer.running);
  timer.toggle(120100);
  const auto paused=timer.remainingMs;
  timer.tick(900000);
  assert(timer.remainingMs==paused && !timer.running);
  timer.toggle(1000000);
  timer.tick(1000000+paused);
  assert(timer.completed && timer.remainingMs==0 && timer.sessions==1);
  timer.tick(20000000);
  assert(timer.sessions==1 && !timer.running); // no automatic unattended cycles
  timer.toggle(20000000);
  assert(timer.resting && timer.remainingMs==300000 && timer.running);
  timer.tick(20300000);
  assert(timer.completed && timer.sessions==1);
  timer.toggle(20300000);
  assert(!timer.resting && timer.remainingMs==1500000);
  timer.reset();
  assert(!timer.keepAwake() && timer.sessions==1 && timer.remainingMs==1500000);
  timer.toggle(UINT32_MAX-10000);
  timer.tick(19999);
  assert(timer.remainingMs==1470000); // millis() rollover
  timer.reset(); timer.toggle(0);
  timer.toggle(1500000); // touching exactly at expiry acknowledges the break
  assert(timer.resting && timer.running && timer.sessions==2);
  puts("PASS: focus pause/resume, completion, break, reset, background timing and rollover");
}
