#include "../boards/175/MotoNav/RideGauge.h"
#include <cassert>

int main() {
  RideGauge gauge;
  gauge.sample({0, 0, 1}, {0, 8, 0}, 25);
  assert(!gauge.valid);
  for (uint32_t t = 50; t < 550; t += 25)
    gauge.sample({0, 0, 1}, {0, 3, 0}, t);
  assert(!gauge.valid);
  gauge.sample({0, 0, 1}, {0, 3, 0}, 550);
  assert(gauge.valid);
  // A stationary gyro can still report nonzero angular velocity.
  for (uint32_t t = 575; t <= 60550; t += 25) {
    const float noise = t % 50 ? 0.2f : -0.2f;
    gauge.sample({0, 0, 1}, {0, 3 + noise, 0}, t);
  }
  assert(gauge.motion.length() < 0.005f && gauge.peak < 0.005f);
  for (uint32_t t = 60575; t <= 62050; t += 25)
    gauge.sample({0.4f, 0, 1}, {0, 3, 0}, t);
  assert(gauge.motion.x > 0.38f && gauge.motion.x < 0.42f);
  assert(gauge.peak > 0.38f && gauge.history(39) > 0.38f);
  gauge.clear();
  assert(!gauge.valid && gauge.peak == 0 && gauge.history(39) == 0);

  // Rotate 90 degrees in place. Removing gravity should not register a turn at 1 G.
  for (uint32_t t = 0; t <= 500; t += 25)
    gauge.sample({0, 0, 1}, {0, 3, 0}, t);
  for (uint32_t t = 25; t <= 1000; t += 25) {
    const float angle = t * 0.00157079633f;
    gauge.sample({-sinf(angle), 0, cosf(angle)}, {0, 93, 0}, 500 + t);
  }
  assert(gauge.peak < 0.06f);
  gauge.restartSensor();
  for (uint32_t t = 2000; t <= 2500; t += 25)
    gauge.sample({1, 0, 0}, {}, t);
  assert(gauge.valid && gauge.motion.length() == 0);

  gauge.clear();
  // A slow tilt can pass the rate threshold but must restart the calibration window.
  for (uint32_t t = 0; t <= 1000; t += 25) {
    const float angle = t * 0.00008726646f;
    gauge.sample({-sinf(angle), 0, cosf(angle)}, {0, 5, 0}, t);
  }
  assert(!gauge.valid);
}
