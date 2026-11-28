#pragma once
#include "../../resources/GaugeLabels.h"
#include "../graphics/HondaRearSprite.h"

namespace LeanGaugeFace {
constexpr uint16_t mint = 0x3FD8;
void label(GaugeLabels::Bitmap b, int center, int y, uint16_t color) {
  gfx->drawBitmap(center-b.w/2, y, b.data, b.w, b.h, color);
}

void drawDegrees(int value, bool valid, int center, int y, int scale, uint16_t color) {
  String number = valid ? (value > 0 ? String("+") : String("")) + String(value) : String("--");
  int width = number.length()*6*scale;
  printCentered(number, center-scale, y, scale, color);
  if (valid) gfx->drawCircle(center+width/2+1, y+scale, scale > 3 ? 4 : 2, color);
}

void draw(bool valid, bool sensorOK, float angle, int left, int right, float liveG,
          float peakG, float forward, int speed) {
  drawDialBackground(0, 0, LCD_WIDTH, LCD_HEIGHT);
  gfx->fillRoundRect(CX-20,17,100,27,12,DIAL_PANEL);
  drawStatus(DIAL_PANEL);
  label(GaugeLabels::angle,CX,48,DIAL_MUTED);
  drawDegrees(lroundf(angle),valid,CX,76,6,mint);

  auto extreme = [&](int x,GaugeLabels::Bitmap title,int value) {
    gfx->fillRoundRect(x-49,132,98,49,10,DIAL_PANEL);
    gfx->drawRoundRect(x-49,132,98,49,10,DIAL_BORDER);
    label(title,x,135,DIAL_MUTED);
    drawDegrees(value,valid,x,159,2,C_WHITE);
  };
  extreme(108,GaugeLabels::left,left);
  extreme(358,GaugeLabels::right,right);

  // Dedicated rear view rotates about the tire contact with the live lean.
  HondaRearSprite::draw(CX,292,valid ? angle : 0.0f,
      [](int x,int y,int width,uint16_t color) { gfx->drawFastHLine(x,y,width,color); });
  if (valid) {
    gfx->drawFastHLine(CX-62,310,125,DIAL_BORDER);
    for (int x=-60;x<=60;x+=30)
      gfx->drawLine(CX+x,307,CX+x,313,DIAL_MUTED);
    const int marker = lroundf(fmaxf(-60,fminf(60,angle)));
    aaDisc(CX+marker,310,4,mint);
  } else {
    label(sensorOK ? GaugeLabels::wait : GaugeLabels::missing,CX,297,C_ORANGE);
  }

  auto reading = [&](int center,GaugeLabels::Bitmap title,float value,uint16_t ink) {
    gfx->fillRoundRect(center-71,326,142,61,10,DIAL_PANEL);
    gfx->drawRoundRect(center-71,326,142,61,10,DIAL_BORDER);
    label(title,center,330,DIAL_MUTED);
    printCentered(valid ? String(value,2) : String("--"),center-9,357,3,ink);
    printCentered("G",center+45,363,2,DIAL_MUTED);
  };
  reading(156,GaugeLabels::live,liveG,mint);
  reading(310,GaugeLabels::peak,peakG,C_WHITE);

  // Symmetric braking / acceleration bar, separate from the G-value cards.
  label(GaugeLabels::brake,145,394,DIAL_MUTED);
  label(GaugeLabels::accel,321,394,DIAL_MUTED);
  for (int i=-4;i<=4;++i) {
    const bool lit=valid && (i==0 || (i>0 && forward>=i*0.10f) ||
                                             (i<0 && forward<=i*0.10f));
    gfx->fillRoundRect(CX+i*12-4,400,8,6,2,
                       lit ? (i<0 ? C_ORANGE : mint) : DIAL_BORDER);
  }
  // GPS speed remains useful while the IMU is settling or unavailable.
  printCentered((speed>=0 ? String(speed) : String("--"))+" km/h",CX,423,2,C_WHITE);
  drawPageDots();
}
}
