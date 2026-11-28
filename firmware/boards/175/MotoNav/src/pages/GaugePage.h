#pragma once
#include <sensor/imu/qmi8658/SensorQMI8658.hpp>
#include "../../RideGauge.h"

static SensorQMI8658 gaugeImu;
static RideGauge gauge;
static bool gaugeSensorOK = false;
static int gaugeGpsSpeed = -1, gaugeNavSpeed = -1;
static uint32_t gaugeGpsAt = 0, gaugeNavSpeedAt = 0;

void gaugeInit() {
  const bool found = gaugeImu.begin(Wire, QMI8658_L_SLAVE_ADDRESS, IIC_SDA, IIC_SCL) ||
                     gaugeImu.begin(Wire, QMI8658_H_SLAVE_ADDRESS, IIC_SDA, IIC_SCL);
  gaugeSensorOK = found &&
      gaugeImu.configAccel(SensorQMI8658::AccelRange::FS_4G, SensorQMI8658::AccelODR::ODR_112Hz) &&
      gaugeImu.configGyro(SensorQMI8658::GyroRange::FS_512DPS, SensorQMI8658::GyroODR::ODR_112Hz);
  Serial.println(gaugeSensorOK ? "G-FORCE QMI8658 ready" : "G-FORCE QMI8658 unavailable");
}

#include "LeanGaugeFace.h"
static int leftPeak = 0, rightPeak = 0;
static int lastGaugeRotation = -1;
static String pendingTelemetry;

void gaugeZero() {
  gauge.clear();
  leftPeak = rightPeak = 0;
}

static int currentGaugeSpeed(uint32_t now) {
  const bool linked = bleConnected && bleAuthed;
  if (linked && gaugeGpsSpeed >= 0 && now - gaugeGpsAt < 3500) return gaugeGpsSpeed;
  if (linked && inNav && gaugeNavSpeed >= 0 && now - gaugeNavSpeedAt < 3500) return gaugeNavSpeed;
  return -1;
}

void drawGaugePage() {
  onWaitScreen = false;
  frameIsMap = false;
  const uint32_t now = millis();
  const float radians = screenDeg * PI / 180.0f;
  const float c = cosf(radians), s = sinf(radians);
  LeanGaugeFace::draw(gauge.valid, gaugeSensorOK, gauge.lean(c,s), leftPeak, rightPeak,
                      gauge.motion.length(), gauge.peak, gauge.forwardG(c,s),
                      currentGaugeSpeed(now));
  needFlush = true;
}

void gaugeTick() {
  static bool requesting = false, wasActive = false, sensorRunning = false;
  static uint32_t requestAt = 0, sampleAt = 0, drawAt = 0, lastSample = 0, telemAt = 0;
  static int winLeanDeg = 0;
  static float winFwdG = 0.0f, winPeakG = 0.0f;
  const uint32_t now = millis();
  const bool visible = page == FixedPageLayout::gaugePage;
  const bool linked = bleConnected && bleAuthed;
  const bool bgTrack = linked && inNav;
  const bool active = visible || bgTrack;

  if (!linked) {
    requesting = false;
    gaugeGpsSpeed = -1;
  } else if (!pendingEvt.length() && (visible != requesting || (visible && now-requestAt >= 2000))) {
    pendingEvt = visible ? "T,G,1" : "T,G,0";
    requesting = visible;
    requestAt = now;
  }
  if (!active) {
    if (wasActive) {
      if (gaugeSensorOK) {
        gaugeImu.disableAccel();
        gaugeImu.disableGyro();
      }
      sensorRunning = false;
      gauge.restartSensor();
    }
    wasActive = false;
    return;
  }
  if (!wasActive) {
    // Only actual entry (or navigation start) starts a fresh run; swipe previews do not.
    gaugeZero();
    lastGaugeRotation = screenDeg;
    winLeanDeg = 0; winFwdG = 0.0f; winPeakG = 0.0f; telemAt = now;
    sensorRunning = gaugeSensorOK && gaugeImu.enableAccel() && gaugeImu.enableGyro();
    if (gaugeSensorOK && !sensorRunning) {
      gaugeImu.disableAccel();
      gaugeImu.disableGyro();
    }
    lastSample = now;
    wasActive = true;
  }
  if (lastGaugeRotation != screenDeg) {
    lastGaugeRotation = screenDeg;
    gaugeZero();
  }
  if (sensorRunning && now-sampleAt >= 10) {
    sampleAt = now;
    AccelerometerData accel;
    GyroscopeData gyro;
    if (gaugeImu.readAccel(accel) && gaugeImu.readGyro(gyro)) {
      constexpr float g = 9.80665f;
      const int spd = currentGaugeSpeed(now);
      gauge.sample({accel.mps2.x/g, accel.mps2.y/g, accel.mps2.z/g},
                   {gyro.dps.x, gyro.dps.y, gyro.dps.z}, now, spd >= 0 ? (float)spd : -1.0f);
      if (gauge.valid) {
        const float radians = screenDeg * PI / 180.0f;
        const float c = cosf(radians), s = sinf(radians);
        const int lean = lroundf(gauge.lean(c, s));
        leftPeak = min(leftPeak, lean);
        rightPeak = max(rightPeak, lean);
        if (abs(lean) >= abs(winLeanDeg)) winLeanDeg = lean;
        const float fwd = gauge.forwardG(c, s);
        if (fabsf(fwd) >= fabsf(winFwdG)) winFwdG = fwd;
        const float liveG = gauge.motion.length();
        if (liveG > winPeakG) winPeakG = liveG;
      }
      lastSample = now;
    }
    if (now-lastSample > 250) gauge.restartSensor();
  }
  // Stream 1 Hz lean & G-force telemetry to phone during navigation or when gauge is open.
  if (linked && gauge.valid && (inNav || visible) && now - telemAt >= 1000) {
    telemAt = now;
    const float radians = screenDeg * PI / 180.0f;
    const int liveLean = lroundf(gauge.lean(cosf(radians), sinf(radians)));
    char buf[40];
    snprintf(buf, sizeof(buf), "G,%d,%d,%d,%d",
             liveLean, winLeanDeg, (int)lroundf(winFwdG * 100.0f), (int)lroundf(winPeakG * 100.0f));
    pendingTelemetry = buf;
    winLeanDeg = 0; winFwdG = 0.0f; winPeakG = 0.0f;
  }
  if (visible && !callOn && !pairOn && !sliding && now-drawAt >= 100) {
    drawAt = now;
    drawGaugePage();
  }
}
