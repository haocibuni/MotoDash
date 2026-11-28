#pragma once
// 进度环动画和导航页面。由 MotoNav.ino 按依赖顺序包含，仅编译一次。
#include "../../TurnRingMotion.h"
TurnRingMotion turnRingMotion;
uint32_t ringAnimationDrawAt = 0;
void updateRingTarget() {
  bool hasRing = (navDir != "S") && navDist <= STAGE_FAR_M;
  float target = hasRing ? (float)(STAGE_FAR_M - navDist) / STAGE_FAR_M : 0;
  const uint32_t now = millis();
  turnRingMotion.update(ringShown, target, navDir != ringDir || !ringActive || !hasRing, now);
  ringShown = turnRingMotion.value(now);
  ringTarget = target;
  ringActive = hasRing;
  ringDir = navDir;
}

void animateRing() {
  if (!inNav || !ringActive || staleShown || rerouteAt) return;
  const uint32_t now = millis();
  if (now - ringAnimationDrawAt < 33) return;
  ringAnimationDrawAt = now;
  const float next = turnRingMotion.value(now);
  if (next == ringShown) return;
  ringShown = next;
  navDirty = true;
}

// Beeline 极简罗盘模式：纯黑省电高对比度抗晒仪表，不渲染栅格底图。
void drawBeelineCompass() {
  gfx->fillScreen(C_BLACK);
  const bool over = hasCam && camLimit > 0 && speedKmh > camLimit;
  const bool isS = (navDir == "S");
  const bool isNear = !isS && navDist <= STAGE_NEAR_M;
  const uint16_t accent = over ? C_RED : (isNear ? C_ORANGE : 0x3FD8);

  // 高对比度 36 刻度极简外环
  constexpr int outerR = 224;
  for (int i = 0; i < 36; ++i) {
    const float a = (i * 10 - 90) * PI / 180.0f;
    const bool major = (i % 3 == 0);
    const int innerR = outerR - (major ? 12 : 5);
    const uint16_t c = major ? (i == 0 ? accent : 0x7BEF) : 0x2945;
    gfx->drawLine(CX + lroundf(cosf(a) * innerR), CX + lroundf(sinf(a) * innerR),
                  CX + lroundf(cosf(a) * outerR), CX + lroundf(sinf(a) * outerR), c);
  }
  const float tp = ringActive ? -1 : tripFrac();
  if (tp >= 0) drawTripRing(tp);
  if (ringActive) drawRingProgress(ringShown, isNear ? 15 : 11, isNear ? C_ORANGE : accent);
  if (over) fillRingBand(0, 1, 227, 233, C_RED);

  drawStatus();
  drawSpeedBlock(over);

  // 居中超大高对比度转向指针 / 巡航罗盘
  if (cruiseOn) {
    gfx->drawCircle(CX, 210, 58, 0x2945);
    gfx->fillTriangle(CX, 152, CX - 26, 236, CX, 218, accent);
    gfx->fillTriangle(CX, 152, CX + 26, 236, CX, 218, C_WHITE);
    printCentered("COMPASS", CX, 286, 3, DIAL_MUTED);
  } else {
    const bool lanes = laneN > 0;
    const float iconTop = ICON_TOP, iconBot = (lanes ? LANES_Y : DIST_Y) - 6;
    drawBigIcon(navDir.length() ? navDir : "S", isNear ? C_ORANGE : C_WHITE,
                lanes ? ICON_CY_LANE : ICON_CY, lanes ? 0.92f : 1.08f, iconTop, iconBot);
    if (lanes) drawLanes(LANES_Y);
    printCentered(distText(navDist), CX, lanes ? DIST_Y_LANE : DIST_Y, lanes ? 6 : 7, C_WHITE);
    drawTextImg(0, lanes ? ROAD_Y_LANE : ROAD_Y, 0xEE);
    drawTextImg(1, BOTTOM_Y, 0xAA);
  }
  drawNavHints(128);
  needFlush = true;
}

// 按当前全部状态画一整帧导航画面
void drawNavFrame() {
  onWaitScreen = false;                                 // v3.6 离开首页，猫猫不再动
  if (mapModeActive()) { drawMapFrame(); return; }      // v2.0 小地图（含画中画路口放大图浮层）
  viewInit = false;
  if (crossValid && !cruiseOn) { drawCrossNavFrame(); return; }   // 纯导航模式兜底三段式路口放大图
  viewInit = false;
  if (beelineMode) { drawBeelineCompass(); return; }    // local.18 Beeline 极简罗盘模式
  if (cruiseOn) {                                       // v4.8 巡航但还没有地图：只显示车速和测速
    gfx->fillScreen(C_BLACK);
    bool over = hasCam && camLimit > 0 && speedKmh > camLimit;
    if (over) fillRingBand(0, 1, 228, 233, C_RED);
    drawStatus();
    drawSpeedBlock(over);
    printCentered("CRUISE", CX, 300, 4, C_CYAN);
    needFlush = true;
    return;
  }
  gfx->fillScreen(C_BLACK);
  bool isS = (navDir == "S");
  bool isFar = !isS && navDist > STAGE_FAR_M;
  bool lanes = laneN > 0;                               // 有车道数据时即显示
  bool over = hasCam && camLimit > 0 && speedKmh > camLimit;
  float laneK = lanes ? 0.85f : 1.0f;
  float iconCy = lanes ? ICON_CY_LANE : ICON_CY;

  // 边缘：进度环 / 超速红边
  float tp = ringActive ? -1 : tripFrac();              // v7.4 平时外圈是行程环，转弯倒计时时让位
  if (tp >= 0) drawTripRing(tp);
  else if (!isS) drawRingTrack();
  if (ringActive) {
    bool isNear = navDist <= STAGE_NEAR_M;
    drawRingProgress(ringShown, isNear ? 14 : 10, isNear ? C_ORANGE : C_YELLOW);
  }
  if (over) fillRingBand(0, 1, 228, 233, C_RED);

  drawStatus();
  drawSpeedBlock(over);

  // 中间图标
  // v1.8.2 图标可用区域：车速下方 ~ 车道（或距离数字）上方，各留 8 像素
  float iconTop = ICON_TOP, iconBot = (lanes ? LANES_Y : DIST_Y) - 8;
  if (isFar)     drawPreview(navDir, iconCy, 0.66f * laneK, iconTop, iconBot);
  else if (isS)  drawBigIcon("S", C_WHITE, iconCy, laneK, iconTop, iconBot);
  else           drawBigIcon(navDir, navDist <= STAGE_NEAR_M ? C_ORANGE : C_WHITE, iconCy, laneK, iconTop, iconBot);

  // 车道、距离、路名、底部信息
  if (lanes) drawLanes(LANES_Y);
  printCentered(distText(navDist), CX, lanes ? DIST_Y_LANE : DIST_Y, lanes ? 6 : 7, C_WHITE);
  drawTextImg(0, lanes ? ROAD_Y_LANE : ROAD_Y, 0xDD);
  drawTextImg(1, BOTTOM_Y, 0x99);                      // v1.7.3：常驻显示
  drawNavHints(128);                                    // v5.0
  needFlush = true;
}
