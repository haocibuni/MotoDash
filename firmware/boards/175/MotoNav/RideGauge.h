#pragma once
#include <cmath>
#include <stdint.h>

class RideGauge {
public:
  struct Vector {
    float x, y, z;
    float length() const { return sqrtf(x*x + y*y + z*z); }
  };
  static constexpr int historySize = 40;
  Vector motion{};
  float peak = 0;
  bool valid = false;

  void clear() { *this = RideGauge{}; }
  void restartSensor() { valid = false; zeroSamples = 0; filterReady = false; }
  float history(int column) const { return trace[(next + column) % historySize]; }

  // Screen-right axis in the IMU frame, and forward along the calibrated road plane.
  float lean(float c, float s) const {
    auto angle = [&](Vector v) { return asinf(fmaxf(-1, fminf(1, v.x*c - v.y*s))); };
    return (angle(neutral) - angle(gravity))*57.2957795f;
  }
  float forwardG(float c, float s) const {
    Vector forward{neutral.z*s, neutral.z*c, -neutral.x*s-neutral.y*c};
    float length = forward.length();
    return length < 0.1f ? 0 : (motion.x*forward.x + motion.y*forward.y + motion.z*forward.z)/length;
  }

  // Two-stage low-pass vibration filter (~6 Hz) + GPS-speed centripetal turn compensation.
  void sample(Vector rawAccel, Vector rawGyroDps, uint32_t now, float speedKmh = -1.0f) {
    const float rawNorm = rawAccel.length();
    if (!std::isfinite(rawNorm) || rawNorm < 0.01f || !std::isfinite(rawGyroDps.length())) {
      zeroSamples = 0;
      return;
    }
    const uint32_t delta = now - last;
    last = now;
    if (delta > 250) restartSensor();
    if (!valid) {
      calibrate(rawAccel, rawNorm, rawGyroDps, now);
      return;
    }

    // Cascaded 2nd-order low-pass filter on both accel & gyro (matched phase) to reject engine buzz.
    const float dtSec = fmaxf(0.002f, fminf(0.1f, delta * 0.001f));
    constexpr float tau = 0.0265f; // ~6 Hz cutoff
    const float alpha = dtSec / (tau + dtSec);
    if (!filterReady) {
      accLP1 = accLP2 = rawAccel;
      gyrLP1 = gyrLP2 = rawGyroDps;
      filterReady = true;
    } else {
      accLP1 = lerp(accLP1, rawAccel, alpha);
      accLP2 = lerp(accLP2, accLP1, alpha);
      gyrLP1 = lerp(gyrLP1, rawGyroDps, alpha);
      gyrLP2 = lerp(gyrLP2, gyrLP1, alpha);
    }
    const Vector accel = accLP2;
    const Vector gyroDps = gyrLP2;
    const float norm = accel.length();
    if (norm < 0.01f) return;

    // Gravity rotates opposite to the board.
    const float dt = delta * 0.00001745329252f;
    const Vector g = gravity;
    const Vector rate{gyroDps.x - gyroBias.x, gyroDps.y - gyroBias.y, gyroDps.z - gyroBias.z};
    gravity = {g.x + (g.y*rate.z - g.z*rate.y)*dt,
               g.y + (g.z*rate.x - g.x*rate.z)*dt,
               g.z + (g.x*rate.y - g.y*rate.x)*dt};
    const Vector residual{accel.x-gravity.x, accel.y-gravity.y, accel.z-gravity.z};

    if (speedKmh >= 10.0f) {
      // Coordinated motorcycle turn: expected resultant magnitude is sqrt(1 + (v*w/g)^2).
      const float v = speedKmh / 3.6f;
      const float yawRad = (rate.x*neutral.x + rate.y*neutral.y + rate.z*neutral.z) * 0.01745329252f;
      const float latG = fmaxf(-1.5f, fminf(1.5f, (v * yawRad) / 9.80665f));
      const float expectedNorm = sqrtf(1.0f + latG*latG);
      if (fabsf(yawRad) < 0.03f && rate.length() < 3.0f && fabsf(norm - 1.0f) < 0.06f && residual.length() < 0.10f) {
        // Straight steady cruise: gently recenter gravity to cancel gyro drift.
        gravity = {gravity.x + residual.x*0.015f, gravity.y + residual.y*0.015f,
                   gravity.z + residual.z*0.015f};
      } else if (fabsf(yawRad) >= 0.05f && fabsf(norm - expectedNorm) < 0.14f) {
        // Sustained turn: compensate centripetal force by nudging toward kinematic lean plane.
        const float sinBank = latG / expectedNorm;
        const float cosBank = 1.0f / expectedNorm;
        const float curDot = fmaxf(-1.0f, fminf(1.0f, gravity.x*neutral.x + gravity.y*neutral.y + gravity.z*neutral.z));
        // Only apply gentle correction when gyro-tracked roll sign agrees with kinematic turn sign.
        if (fabsf(curDot - cosBank) < 0.25f) {
          const float scale = (norm > 0.01f) ? (1.0f / norm) : 1.0f;
          const Vector estG{accel.x*scale*cosBank + (neutral.x - accel.x*scale*cosBank)*0.0f,
                            accel.y*scale*cosBank, accel.z*scale*cosBank};
          (void)sinBank;
          // Dampen drift in the vertical component toward cos(theta_kin).
          const float corr = (cosBank - curDot) * 0.008f;
          gravity = {gravity.x + neutral.x*corr, gravity.y + neutral.y*corr, gravity.z + neutral.z*corr};
          (void)estG;
        }
      }
    } else if (fabsf(norm - 1.0f) < 0.08f && residual.length() < 0.10f) {
      gravity = {gravity.x + residual.x*0.015f, gravity.y + residual.y*0.015f,
                 gravity.z + residual.z*0.015f};
    }

    const float gNorm = gravity.length();
    if (gNorm > 0.001f) gravity = {gravity.x/gNorm, gravity.y/gNorm, gravity.z/gNorm};
    motion = {motion.x*0.7f + residual.x*0.3f, motion.y*0.7f + residual.y*0.3f,
              motion.z*0.7f + residual.z*0.3f};
    const float value = motion.length();
    if (now - bucketAt >= 1000) {
      trace[next] = bucket;
      next = (next + 1) % historySize;
      bucketAt = now;
      bucket = 0;
    }
    if (value > bucket) bucket = value;
    if (value > peak) peak = value;
  }

private:
  static Vector lerp(Vector a, Vector b, float k) {
    return {a.x + (b.x - a.x)*k, a.y + (b.y - a.y)*k, a.z + (b.z - a.z)*k};
  }
  void calibrate(Vector accel, float norm, Vector gyroDps, uint32_t now) {
    if (fabsf(norm - 1.0f) > 0.12f || gyroDps.length() > 6.0f) {
      zeroSamples = 0;
      return;
    }
    // Require a stable pose before treating the average angular rate as sensor bias.
    const Vector accelChange{accel.x - zeroAccel.x, accel.y - zeroAccel.y, accel.z - zeroAccel.z};
    const Vector gyroChange{gyroDps.x - zeroRate.x, gyroDps.y - zeroRate.y, gyroDps.z - zeroRate.z};
    if (zeroSamples == 0 || accelChange.length() > 0.035f || gyroChange.length() > 1.0f) {
      zeroAt = now;
      zeroSamples = 0;
      zeroAccel = accel;
      zeroRate = gyroDps;
      gyroBias = {};
    }
    ++zeroSamples;
    gyroBias = {gyroBias.x + gyroDps.x, gyroBias.y + gyroDps.y, gyroBias.z + gyroDps.z};
    if (now - zeroAt < 500) return;

    gyroBias = {gyroBias.x / zeroSamples, gyroBias.y / zeroSamples, gyroBias.z / zeroSamples};
    gravity = {accel.x / norm, accel.y / norm, accel.z / norm};
    accLP1 = accLP2 = accel;
    gyrLP1 = gyrLP2 = gyroDps;
    filterReady = true;
    motion = {};
    bucketAt = now;
    bucket = 0;
    neutral = gravity;
    valid = true;
  }

  Vector neutral{}, gravity{}, gyroBias{}, zeroAccel{}, zeroRate{};
  Vector accLP1{}, accLP2{}, gyrLP1{}, gyrLP2{};
  bool filterReady = false;
  uint32_t zeroAt = 0, zeroSamples = 0;
  uint32_t last = 0, bucketAt = 0;
  float trace[historySize]{}, bucket = 0;
  int next = 0;
};
