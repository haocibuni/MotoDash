#pragma once
// Host-side IMU for GaugePageTest; never on the firmware include path.
struct SensorVector { float x=0, y=0, z=0; };
struct AccelerometerData { SensorVector mps2; };
struct GyroscopeData { SensorVector dps; };
constexpr int QMI8658_L_SLAVE_ADDRESS=0x6B, QMI8658_H_SLAVE_ADDRESS=0x6A;
class SensorQMI8658 {
public:
  enum class AccelRange { FS_4G };
  enum class AccelODR { ODR_56Hz, ODR_112Hz };
  enum class GyroRange { FS_512DPS };
  enum class GyroODR { ODR_56Hz, ODR_112Hz };
  SensorVector acceleration{0,0,9.80665f}, rate{};
  bool available=true, enabled=false;
  int starts=0;
  bool begin(int,int,int,int) { return available; }
  bool configAccel(AccelRange,AccelODR) { return available; }
  bool configGyro(GyroRange,GyroODR) { return available; }
  bool enableAccel() { enabled=available; ++starts; return enabled; }
  bool enableGyro() { return available; }
  void disableAccel() { enabled=false; }
  void disableGyro() {}
  bool readAccel(AccelerometerData &a) { a.mps2=acceleration; return enabled; }
  bool readGyro(GyroscopeData &g) { g.dps=rate; return enabled; }
};
