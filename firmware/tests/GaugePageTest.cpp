// Run with -Ifirmware/tests/fakes. Executes the production page lifecycle and IMU filter.
#include <algorithm>
#include <cassert>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <string>
using std::min; using std::max;
struct String : std::string {
  using std::string::string;
  String(const std::string &s):std::string(s){}
  String(int n):std::string(std::to_string(n)){}
  String(float n,int p) { char b[32]; std::snprintf(b,sizeof b,"%.*f",p,n); assign(b); }
};
constexpr float PI=3.14159265358979323846f;
constexpr int LCD_WIDTH=466,LCD_HEIGHT=466,CX=233;
constexpr uint16_t C_WHITE=0xffff,C_ORANGE=0xfd20;
constexpr uint16_t DIAL_PANEL=0x1108,DIAL_BORDER=0x29ec,DIAL_MUTED=0x9cfa,DIAL_ACCENT=0xc289;
#include "../boards/175/MotoNav/resources/HondaNWGPixel.h"
#include "../boards/175/MotoNav/FixedPageLayout.h"
struct Canvas {
  void drawBitmap(int,int,const uint8_t*,int,int,uint16_t){}
  void drawCircle(int,int,int,uint16_t){}
  void fillRoundRect(int,int,int,int,int,uint16_t){}
  void drawRoundRect(int,int,int,int,int,uint16_t){}
  void drawFastHLine(int,int,int,uint16_t){}
  void drawLine(int,int,int,int,uint16_t){}
} canvas;
Canvas *gfx=&canvas;
void printCentered(const String&,int,int,int,uint16_t){}
void drawDialBackground(int,int,int,int){}
void drawStatus(uint16_t){}
void drawHondaNwgSprite(int,int,int){}
void drawPageDots(){}
void aaDisc(int,int,int,uint16_t){}
struct { void println(const char*){} } Serial;
int Wire=0,IIC_SDA=1,IIC_SCL=2;
uint32_t clockMs=1000;
uint32_t millis(){return clockMs;}
int page=0,screenDeg=0;
bool onWaitScreen=true,frameIsMap=false,needFlush=false;
bool bleConnected=false,bleAuthed=false,inNav=false,callOn=false,pairOn=false,sliding=false;
String pendingEvt;
#include "../boards/175/MotoNav/src/pages/GaugePage.h"
void tick(){clockMs+=25;gaugeTick();}
void settle(){for(int i=0;i<21;++i)tick();}

int main(){
  gaugeInit();
  assert(gaugeSensorOK);
  page=FixedPageLayout::gaugePage;
  tick();
  assert(!gauge.valid && gaugeImu.starts==1);
  settle();
  assert(gauge.valid && gauge.peak==0);

  gaugeImu.acceleration.x=0.4f*9.80665f;
  for(int i=0;i<40;++i)tick();
  assert(gauge.peak>0.38f);
  leftPeak=-22;rightPeak=31;
  const float peak=gauge.peak;
  // Redraws and a cancelled swipe must not reset an ongoing session.
  drawGaugePage();
  sliding=true;tick();sliding=false;tick();
  assert(gauge.valid && gauge.peak>=peak && leftPeak==-22 && rightPeak==31);
  assert(gaugeImu.starts==1);

  page=0;tick();
  assert(!gauge.valid && !gaugeImu.enabled);
  // Navigation renders a target page temporarily before committing a swipe.
  page=FixedPageLayout::gaugePage;drawGaugePage();page=0;
  assert(gaugeImu.starts==1 && gauge.peak>=peak);
  page=FixedPageLayout::gaugePage;tick();
  assert(!gauge.valid && gauge.peak==0 && leftPeak==0 && rightPeak==0);
  assert(gaugeImu.starts==2);

  // Motion keeps the page in automatic calibration; no press is needed once still.
  gaugeImu.rate.y=10;
  settle();
  assert(!gauge.valid);
  gaugeImu.rate={};
  gaugeImu.acceleration={4.903325f,0,8.492808f};
  settle();
  assert(gauge.valid && fabsf(gauge.lean(1,0))<0.01f && gauge.peak==0);
  screenDeg=90;tick();
  assert(!gauge.valid);
  settle();assert(gauge.valid);
  std::puts("PASS: automatic entry calibration, re-entry peak reset, motion settling, previews, rotation");
}
