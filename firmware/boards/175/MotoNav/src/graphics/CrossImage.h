#pragma once
// 高德路口放大图（JPEG）解码与三段式圆屏渲染。由 MotoNav.ino 按依赖顺序包含，仅编译一次。
#include <esp32s3/rom/tjpgd.h>

#define CROSS_MAX_BYTES  (64 * 1024)
#define CROSS_MAX_W      320
#define CROSS_MAX_H      200
#define CROSS_WORK_BYTES 4096

uint16_t *crossPixels = nullptr;
uint8_t *crossWork = nullptr;
int crossW = 0, crossH = 0;
bool crossValid = false;
unsigned long crossAt = 0;

struct CrossJpegCtx {
  const uint8_t *src;
  uint32_t len;
  uint32_t pos;
  int outW;
  int outH;
};

static UINT crossJpegInput(JDEC *jd, BYTE *buf, UINT nbyte) {
  CrossJpegCtx *ctx = (CrossJpegCtx *)jd->device;
  uint32_t rem = ctx->pos < ctx->len ? (ctx->len - ctx->pos) : 0;
  uint32_t take = nbyte < rem ? nbyte : rem;
  if (buf && take > 0) memcpy(buf, ctx->src + ctx->pos, take);
  ctx->pos += take;
  return take;
}

static UINT crossJpegOutput(JDEC *jd, void *bitmap, JRECT *rect) {
  CrossJpegCtx *ctx = (CrossJpegCtx *)jd->device;
  if (!crossPixels || !bitmap) return 0;
  const uint8_t *rgb = (const uint8_t *)bitmap;
  const int rw = rect->right - rect->left + 1;
  for (int y = rect->top; y <= rect->bottom; y++) {
    const uint8_t *rowSrc = rgb + (size_t)(y - rect->top) * rw * 3;
    if (y < 0 || y >= ctx->outH) continue;
    uint16_t *rowDst = crossPixels + (size_t)y * ctx->outW;
    for (int x = rect->left; x <= rect->right; x++) {
      if (x >= 0 && x < ctx->outW) {
        const uint8_t r = rowSrc[0], g = rowSrc[1], b = rowSrc[2];
        rowDst[x] = ((uint16_t)(r & 0xF8) << 8) | ((uint16_t)(g & 0xFC) << 3) | (b >> 3);
      }
      rowSrc += 3;
    }
  }
  return 1;
}

void crossInit() {
  bulks[5].cap = CROSS_MAX_BYTES;
  bulks[5].buf = (uint8_t *)ps_malloc(CROSS_MAX_BYTES);
  crossPixels = (uint16_t *)ps_malloc((size_t)CROSS_MAX_W * CROSS_MAX_H * sizeof(uint16_t));
  crossWork = (uint8_t *)malloc(CROSS_WORK_BYTES);
  crossValid = false;
  crossW = 0;
  crossH = 0;
  crossAt = 0;
}

void clearCrossImage() {
  crossValid = false;
  crossW = 0;
  crossH = 0;
  crossAt = 0;
  bulks[5].id = -1;
  bulks[5].total = 0;
  bulks[5].parts = 0;
  bulks[5].got = 0;
  bulks[5].done = false;
  memset(bulks[5].mask, 0, sizeof(bulks[5].mask));
}

bool parseCrossImage(const uint8_t *p, uint32_t len) {
  if (!p || len < 16 || len > CROSS_MAX_BYTES || !crossPixels || !crossWork) return false;
  if (p[0] != 0xFF || p[1] != 0xD8) return false;
  CrossJpegCtx ctx = {p, len, 0, 0, 0};
  JDEC jd;
  if (jd_prepare(&jd, crossJpegInput, crossWork, CROSS_WORK_BYTES, &ctx) != JDR_OK) return false;
  uint8_t scale = 0;
  while (scale < 3 && (((int)jd.width >> scale) > CROSS_MAX_W || ((int)jd.height >> scale) > CROSS_MAX_H)) {
    scale++;
  }
  ctx.outW = (int)(jd.width >> scale);
  ctx.outH = (int)(jd.height >> scale);
  if (ctx.outW <= 0 || ctx.outH <= 0 || ctx.outW > CROSS_MAX_W || ctx.outH > CROSS_MAX_H) return false;
  if (jd_decomp(&jd, crossJpegOutput, scale) != JDR_OK) return false;
  crossW = ctx.outW;
  crossH = ctx.outH;
  crossValid = true;
  crossAt = millis();
  return true;
}

static void drawCrossCard(int cx, int yCenter, int maxW, int maxH, int radius) {
  if (!crossValid || !crossPixels || crossW <= 0 || crossH <= 0) return;
  uint16_t *fb = gfx->getFramebuffer();
  if (!fb) return;
  const int drawW = min(crossW, maxW);
  const int drawH = min(crossH, maxH);
  const int srcX0 = (crossW - drawW) / 2;
  const int srcY0 = (crossH - drawH) / 2;
  const int dstX0 = cx - drawW / 2;
  const int dstY0 = yCenter - drawH / 2;
  const int r2 = radius * radius;
  for (int j = 0; j < drawH; j++) {
    const int y = dstY0 + j;
    if (y < 0 || y >= LCD_HEIGHT) continue;
    const int dy = j < radius ? (radius - j) : (j >= drawH - radius ? (j - (drawH - radius - 1)) : 0);
    uint16_t *dstRow = fb + y * LCD_WIDTH;
    const uint16_t *srcRow = crossPixels + (size_t)(srcY0 + j) * crossW + srcX0;
    for (int i = 0; i < drawW; i++) {
      const int x = dstX0 + i;
      if (x < 0 || x >= LCD_WIDTH) continue;
      const int dx = i < radius ? (radius - i) : (i >= drawW - radius ? (i - (drawW - radius - 1)) : 0);
      if (dx && dy && (dx * dx + dy * dy > r2)) continue;
      dstRow[x] = srcRow[i];
    }
  }
  gfx->drawRoundRect(dstX0, dstY0, drawW, drawH, radius, 0x4A69);
}

// 小地图画中画浮层：将路口放大图卡片浮叠在顶部车速与车头标之间，返回卡片下沿 y（供多车道胶囊紧贴下方）
int mapCrossBottomY() {
  if (!crossValid || cruiseOn || crossW <= 0 || crossH <= 0) return 0;
  const int drawH = min(crossH, 144);
  const int y0 = hasCam ? 106 : 96;
  return y0 + drawH;
}

void drawMapCrossOverlay() {
  if (!crossValid || cruiseOn || !crossPixels || crossW <= 0 || crossH <= 0) return;
  const int drawW = min(crossW, 224);
  const int drawH = min(crossH, 144);
  const int y0 = hasCam ? 106 : 96;
  const int yCenter = y0 + drawH / 2;
  drawCrossCard(CX, yCenter, drawW, drawH, 10);
  // 外层深色细描边，在亮色底图（如龙珠雷达/原版）上更有立体对比
  const int dstX0 = CX - drawW / 2;
  gfx->drawRoundRect(dstX0 - 1, y0 - 1, drawW + 2, drawH + 2, 11, C_BLACK);
}

// 三段式路口放大图导航页：顶部车速/车道 + 中间路口实景图 + 底部转向/距离/路名/行程 + 外圈倒计时环
void drawCrossNavFrame() {
  gfx->fillScreen(C_BLACK);
  const bool isS = (navDir == "S");
  const bool isNear = !isS && navDist <= STAGE_NEAR_M;
  const bool over = hasCam && camLimit > 0 && speedKmh > camLimit;

  // 外圈进度环 / 超速红边
  const float tp = ringActive ? -1.0f : tripFrac();
  if (tp >= 0) drawTripRing(tp);
  else if (!isS) drawRingTrack();
  if (ringActive) drawRingProgress(ringShown, isNear ? 14 : 10, isNear ? C_ORANGE : C_YELLOW);
  if (over) fillRingBand(0, 1, 228, 233, C_RED);

  // 顶部段：状态栏 + 紧凑车速/限速牌 + 车道线
  drawStatus();
  if (speedKmh >= 0) {
    const int sx = hasCam ? CX - 42 : CX;
    printCentered(String(speedKmh), sx, 44, 4, over ? C_RED : C_WHITE);
    printCentered("km/h", sx, 78, 1, over ? 0xFC10 : C_GREY);
    if (hasCam) {
      const int bx = CX + 50, by = 60;
      aaDisc(bx, by, 23, C_SIGNRED);
      aaDisc(bx, by, 17, C_WHITE);
      String lim = String(camLimit);
      int sz = lim.length() >= 3 ? 2 : 3;
      printCentered(lim, bx, by - 4 * sz, sz, C_BLACK);
      printCentered(distText(camDist), bx, by + 26, 1, over ? 0xFC10 : C_GREY);
    }
  }
  const bool hasLanes = laneN > 0;
  if (hasLanes) drawLanesAt(CX, 96, 236, 26);

  // 中间段：路口实景图圆角卡片（根据有无车道线微调垂直中心）
  const int cardCenterY = hasLanes ? 214 : 204;
  drawCrossCard(CX, cardCenterY, 300, 164, 16);

  // 底部段：转向小箭头 + 距离 + 路名 + 底部行程
  const int distY = 306;
  const bool showSmallArrow = navDir.length() > 0 && navDir != "S";
  if (showSmallArrow) {
    drawBigIconAt(navDir, isNear ? C_ORANGE : C_WHITE, distY + 18, 0.36f, CX - 92, distY - 2, distY + 40, 44);
    printCentered(distText(navDist), CX + 16, distY, 5, C_WHITE);
  } else {
    printCentered(distText(navDist), CX, distY, 5, C_WHITE);
  }
  drawTextImg(0, 356, 0xEE, 300, 32);
  if (imgs[1].showW > 0) drawTextImg(1, 392, 0xAA, 260, 26);
  else if (tripOn) drawTripLine(394);

  drawNavHints(128);
  needFlush = true;
}
