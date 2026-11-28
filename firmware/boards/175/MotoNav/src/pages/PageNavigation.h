#pragma once
// 音乐页面、手势换页和数据中断提示。由 MotoNav.ino 按依赖顺序包含，仅编译一次。
// ---- v5.5 跟手换页 ----
// 触摸坐标和画面方向相反时改成 1（拖动时画面往手指反方向走就是反了）
#define TOUCH_FLIP_X 1      // v5.5.1 实测左右是反的
#define TOUCH_FLIP_Y 1      // 实机坐标确认：上下也反向；点按和手势使用同一校正
constexpr int DRAG_START = 10;
constexpr int MUSIC_DRAG_START = 24;
uint16_t *slideOld = nullptr, *slideNew = nullptr;
int16_t chordHalf[LCD_HEIGHT];   // 每一行在圆里的半宽（圆外不用算）
bool chordReady = false;
void drawNavFrame();

constexpr int MUSIC_COVER_Y = 182;
constexpr int MUSIC_COVER_RADIUS = 95;
constexpr int MUSIC_SKIP_Y = 326;
constexpr int MUSIC_SKIP_OFFSET = 143;
constexpr int MUSIC_PLAY_RADIUS = 38;
constexpr int MUSIC_SKIP_RADIUS = 31;
constexpr uint16_t MUSIC_PRESSED_ACCENT = 0xE3AC;
unsigned long musicPositionAt = 0;
unsigned int musicPositionMs = 0, musicDurationMs = 0;

void drawMusicCover(bool showCover) {
  const TextImg &cover = imgs[MUSIC_COVER_SLOT];
  if (!showCover || !cover.showW || !cover.showH || !cover.show) {
    aaDisc(CX, MUSIC_COVER_Y, MUSIC_COVER_RADIUS, DIAL_PANEL);
    gfx->drawCircle(CX, MUSIC_COVER_Y, 77, DIAL_BORDER);
    gfx->drawCircle(CX, MUSIC_COVER_Y, 57, DIAL_BORDER);
    return;
  }
  const int radius = MUSIC_COVER_RADIUS;
  for (int y = -radius; y <= radius; ++y) {
    const int half = (int)sqrtf(radius * radius - y * y);
    const uint8_t *row = cover.show + ((y + radius) * cover.showH / (2 * radius + 1)) * cover.showW;
    for (int x = -half; x <= half; ++x) {
      const uint8_t pixel = row[(x + radius) * cover.showW / (2 * radius + 1)];
      const int r = pixel >> 5, g = (pixel >> 2) & 7, b = pixel & 3;
      const uint16_t rgb = ((r * 31 / 7) << 11) | ((g * 63 / 7) << 5) | (b * 31 / 3);
      gfx->drawPixel(CX + x, MUSIC_COVER_Y + y, rgb);
    }
  }
}

void drawMusicProgress(double progress) {
  constexpr int radius = MUSIC_COVER_RADIUS + 11;
  constexpr int sweep = 328;
  for (int i = 0; i <= sweep; i += 2) {
    const float a = (106 + i) * PI / 180.0f;
    aaDisc(CX + cosf(a) * radius, MUSIC_COVER_Y + sinf(a) * radius, 2.4f,
           progress > 0 && i <= progress * sweep ? DIAL_ACCENT : DIAL_BORDER);
  }
}

void drawMusic() {
  onWaitScreen = false;
  frameIsMap = false;
  drawDialBackground(0, 0, LCD_WIDTH, LCD_HEIGHT);
  const bool linked = bleConnected && bleAuthed;
  const bool mediaAvailable = linked && hidMusicMode && appleMedia.available;
  double duration = mediaAvailable ? AppleMediaData::duration(appleMedia.values[3].text.c_str()) : 0;
  double elapsed = 0;
  if (duration > 0 && appleMedia.playback.known) {
    elapsed = appleMedia.playback.elapsed;
    if (appleMedia.playback.state != 0)
      elapsed += appleMedia.playback.rate * (millis() - appleMedia.playbackAt) / 1000.0;
  } else if (!hidMusicMode && linked && musicHave && musicDurationMs) {
    duration = musicDurationMs / 1000.0;
    elapsed = (musicPositionMs + (musicPlaying ? (uint32_t)(millis() - musicPositionAt) : 0)) / 1000.0;
  } else {
    duration = 0;
  }
  elapsed = constrain(elapsed, 0.0, duration);

  char time[6], date[11];
  homeClock.format(millis(), time, date);
  printCentered(time, CX, 43, 3, C_WHITE);
  drawMusicCover(linked && musicHave && (!hidMusicMode || musicCoverMatchesAMS()));
  drawMusicProgress(duration > 0 ? elapsed / duration : 0);

  const bool canPlay = linked && (hidMusicMode ? (hidMediaReady() || appleMedia.controlReady(1)) : musicHave);
  aaDisc(CX, MUSIC_COVER_Y, MUSIC_PLAY_RADIUS, canPlay ? (musicPressed == 1 ? MUSIC_PRESSED_ACCENT : DIAL_ACCENT) : DIAL_BORDER);
  if (musicPlaying && linked) {
    gfx->fillRect(CX - 14, MUSIC_COVER_Y - 15, 9, 30, C_WHITE);
    gfx->fillRect(CX + 5, MUSIC_COVER_Y - 15, 9, 30, C_WHITE);
  } else {
    gfx->fillTriangle(CX - 10, MUSIC_COVER_Y - 16, CX - 10, MUSIC_COVER_Y + 16, CX + 17, MUSIC_COVER_Y, C_WHITE);
  }
  for (int sign : {-1, 1}) {
    const int i = sign < 0 ? 0 : 2;
    const int x = CX + sign * MUSIC_SKIP_OFFSET, y = MUSIC_SKIP_Y;
    const bool enabled = linked && (hidMusicMode ? (hidMediaReady() || appleMedia.controlReady(i)) : musicHave);
    const uint16_t color = enabled ? (musicPressed == i ? MUSIC_PRESSED_ACCENT : C_WHITE) : DIAL_MUTED;
    gfx->fillTriangle(x - sign * 9, y - 12, x - sign * 9, y + 12, x + sign * 10, y, color);
    gfx->fillRect(x + sign * 14 - 2, y - 13, 5, 26, color);
  }

  if (duration > 0) {
    const int sec = (int)elapsed, total = (int)duration;
    char position[32];
    snprintf(position, sizeof(position), "%d:%02d / %d:%02d", sec / 60, sec % 60, total / 60, total % 60);
    printCentered(position, CX, 295, 1, DIAL_MUTED);
  }
  if (linked && imgs[5].showW) {
    drawTextImg(5, 313, 0xFF, 214, 32);
    drawTextImg(6, 349, 0xCC, 220, 24);
  } else {
    printCentered(linked ? "OPEN A MUSIC APP" : "PHONE OFFLINE", CX, 319, 2, C_WHITE);
  }

  if (mediaAvailable && musicLyrics && imgs[12].showW)
    drawTextImg(12, 382, 0xEE, 248, 29);
  drawPageDots();
  needFlush = true;
}

// 拖动状态
bool dragging = false;
int dragTarget = 0, dragSign = 1;
int dragWeatherDetail = 0;
bool dragHoriz = true;
float dragP = 0, dragV = 0;                 // 新页面已经进来多少像素；速度（像素/毫秒）
unsigned long dragT = 0;

uint16_t *shownFrame() {
  if (fbBuf[1] && flushSrc) return flushSrc;
  return gfx->getFramebuffer();
}

static inline uint16_t dim565(uint16_t c, uint32_t k) {   // k: 0~32，32 = 原样
  uint32_t r = (c >> 11) & 31, g = (c >> 5) & 63, b = c & 31;
  return (uint16_t)(((r * k >> 5) << 11) | ((g * k >> 5) << 5) | (b * k >> 5));
}

// 画一个页面到画布（不改当前页）
void renderPage(int p, int detail) {
  int keep = page;
  int keepDetail = wxDetail;
  bool ks = sliding;
  page = p; sliding = false;
  if (p == 2) drawMusic();
  else if (p == 1) { wxDetail = detail; drawWeather(); }
  else if (p == FixedPageLayout::gaugePage) drawGaugePage();
  else if (p == FixedPageLayout::focusPage) drawDesktopFocus();
  else if (inNav) drawNavFrame();
  else drawWaiting(waitSt);
  page = keep; wxDetail = keepDetail; sliding = ks;
}

// 准备滑动：存下屏幕上的旧画面，在画布上画好目标页面存起来
bool slidePrepare(int target, int detail) {
  const size_t BYTES = (size_t)LCD_WIDTH * LCD_HEIGHT * 2;
  if (!slideOld) slideOld = (uint16_t *)heap_caps_malloc(BYTES, MALLOC_CAP_SPIRAM);
  if (!slideNew) slideNew = (uint16_t *)heap_caps_malloc(BYTES, MALLOC_CAP_SPIRAM);
  if (!slideOld || !slideNew) return false;
  if (!chordReady) {
    for (int y = 0; y < LCD_HEIGHT; y++) {
      float d = y + 0.5f - LCD_HEIGHT / 2.0f, r = LCD_WIDTH / 2.0f + 1;
      chordHalf[y] = d * d < r * r ? (int16_t)ceilf(sqrtf(r * r - d * d)) : 0;
    }
    chordReady = true;
  }
  if (fbBuf[1]) { flushWait(); xSemaphoreGive(flushDone); }   // 等正在推的那帧推完，旧画面才完整
  memcpy(slideOld, shownFrame(), BYTES);
  renderPage(target, detail);
  memcpy(slideNew, gfx->getFramebuffer(), BYTES);
  sliding = true;
  needFlush = false; frameIsMap = false;
  return true;
}

// 合成一帧：新页面已经进来 p 像素（盖在上面），旧页面往同方向退 30%、变暗，交界处一道阴影
void slideCompose(int p) {
  const int W = LCD_WIDTH, H = LCD_HEIGHT;
  if (p < 0) p = 0;
  if (p > (dragHoriz ? W : H)) p = dragHoriz ? W : H;
  uint16_t *fb = gfx->getFramebuffer();
  int full = dragHoriz ? W : H;
  int q = p * 3 / 10;                                   // 旧页面退后的距离
  uint32_t k0 = 32 - (uint32_t)(p * 13 / full);         // 旧页面整体亮度：100% → 约 60%
  const int SH = 22;                                    // 阴影宽度
  if (dragHoriz) {
    static uint8_t colK[LCD_WIDTH];
    for (int x = 0; x < W; x++) {
      int dist = dragSign > 0 ? x - p : (W - p - 1) - x;   // 离交界多远（旧页面这一侧）
      uint32_t k = k0;
      if (p > 0 && dist < SH) k = k * (14 + dist * 18 / SH) / 32;
      colK[x] = (uint8_t)k;
    }
    for (int y = 0; y < H; y++) {
      int h = chordHalf[y];
      if (!h) continue;
      int xa = max(0, W / 2 - h), xb = min(W, W / 2 + h);
      uint16_t *row = fb + (size_t)y * W;
      const uint16_t *o = slideOld + (size_t)y * W, *n = slideNew + (size_t)y * W;
      if (dragSign > 0) {                               // 新页面从左边进来
        int a = xa, b = min(p, xb);
        if (b > a) memcpy(row + a, n + (W - p) + a, (b - a) * 2);
        for (int x = max(p, xa); x < xb; x++) row[x] = colK[x] >= 32 ? o[x - q] : dim565(o[x - q], colK[x]);
      } else {                                          // 新页面从右边进来
        int a = max(W - p, xa), b = xb;
        if (b > a) memcpy(row + a, n + (a - (W - p)), (b - a) * 2);
        for (int x = xa; x < min(W - p, xb); x++) row[x] = colK[x] >= 32 ? o[x + q] : dim565(o[x + q], colK[x]);
      }
      // 新页面前沿一道细亮边，看得出是一张“卡片”盖过来
      if (p > 1 && p < W - 1) {
        int ex = dragSign > 0 ? p - 1 : W - p;
        if (ex >= xa && ex < xb) row[ex] = 0x4A69;
        int ex2 = ex + (dragSign > 0 ? -1 : 1);
        if (ex2 >= xa && ex2 < xb) row[ex2] = 0x2945;
      }
    }
  } else {
    for (int y = 0; y < H; y++) {
      int h = chordHalf[y];
      if (!h) continue;
      int xa = max(0, W / 2 - h), xb = min(W, W / 2 + h);
      uint16_t *row = fb + (size_t)y * W;
      bool isNew = dragSign > 0 ? y < p : y >= H - p;
      if (isNew) {
        int sy = dragSign > 0 ? y + (H - p) : y - (H - p);
        memcpy(row + xa, slideNew + (size_t)sy * W + xa, (xb - xa) * 2);
        int edge = dragSign > 0 ? p - 1 : H - p;                // 前沿细亮边
        if (p > 1 && p < H - 1 && (y == edge || y == edge + (dragSign > 0 ? -1 : 1))) {
          uint16_t ec = y == edge ? 0x4A69 : 0x2945;
          for (int x = xa; x < xb; x++) row[x] = ec;
        }
      } else {
        int sy = dragSign > 0 ? y - q : y + q;
        int dist = dragSign > 0 ? y - p : (H - p - 1) - y;
        uint32_t k = k0;
        if (p > 0 && dist < SH) k = k * (14 + dist * 18 / SH) / 32;
        const uint16_t *o = slideOld + (size_t)sy * W;
        for (int x = xa; x < xb; x++) row[x] = k >= 32 ? o[x] : dim565(o[x], k);
      }
    }
  }
  flushAsync();                                         // 两块画布轮流：推这一帧的同时画下一帧
  needFlush = false; frameIsMap = false;
}

// 换页完成
void slideCommit() {
  const size_t BYTES = (size_t)LCD_WIDTH * LCD_HEIGHT * 2;
  sliding = false; dragging = false;
  page = dragTarget;
  if (page == 1) wxDetail = dragWeatherDetail;
  pageAt = millis();
  memcpy(gfx->getFramebuffer(), slideNew, BYTES);
  needFlush = true; frameIsMap = false;
  if (page == 2) {
    onWaitScreen = false; musicDirty = true; pendingEvt = "T,M,Q";
  } else if (page == 1) {
    onWaitScreen = false;
    wxDirty = false;
    if (!wxHave || millis() - wxAt > 15UL * 60 * 1000) { pendingEvt = "T,W"; wxAskAt = millis(); }
  } else if (page == 0) {
    if (inNav) navDirty = true;
    else drawWaiting(waitSt);
  }
}

bool switchPageWithButton(bool horizontal) {
  const auto next = FixedPageLayout::buttonMove(page, wxDetail, horizontal);
  if (!next.allowed || !slidePrepare(next.page, next.detail)) return false;
  dragTarget = next.page;
  dragWeatherDetail = next.detail;
  slideCommit();
  return true;
}

// 没换成：回到原页面
void slideCancel() {
  sliding = false; dragging = false;
  renderPage(page, wxDetail);
  if (page == 2) musicDirty = true;
  else if (page == 1) wxDirty = false;
  else if (inNav) navDirty = true;
  needFlush = true;
}

// 从 p0 顺势滑到 p1（先快后慢）；ms = 时长
void slideAnimate(float p0, float p1, int ms) {
  unsigned long t0 = millis();
  for (;;) {
    float t = (millis() - t0) / (float)ms;
    if (t >= 1) break;
    float e = 1 - (1 - t) * (1 - t) * (1 - t);         // ease-out
    slideCompose((int)(p0 + (p1 - p0) * e));
  }
  slideCompose((int)p1);
}

// 触摸向量统一换算：先修正芯片坐标的镜像，再按刷屏的逆旋转映射到画布。
// 位移和相对屏幕中心的点都使用这一个函数，避免旋转后点按与手势方向不一致。
void touchVectorToCanvas(float &dx, float &dy) {
  if (TOUCH_FLIP_X) dx = -dx;
  if (TOUCH_FLIP_Y) dy = -dy;
  float ox = dx, oy = dy;
  if (rotFree) { dx = ox * rotCosF + oy * rotSinF; dy = -ox * rotSinF + oy * rotCosF; }
  else if (screenRot == 1) { dx = oy; dy = -ox; }
  else if (screenRot == 2) { dx = -ox; dy = -oy; }
  else if (screenRot == 3) { dx = -oy; dy = ox; }
}

// 手指在拖：(dx, dy) = 从按下到现在的位移
void dragMove(int dx, int dy, unsigned long now) {
  float vx = dx, vy = dy;
  touchVectorToCanvas(vx, vy);
  dx = (int)lroundf(vx); dy = (int)lroundf(vy);
  if (!dragging) {
    const int threshold = page == 2 ? MUSIC_DRAG_START : DRAG_START;
    if (abs(dx) < threshold && abs(dy) < threshold) return;
    dragHoriz = abs(dx) >= abs(dy);
    int d = dragHoriz ? dx : dy;
    dragSign = d > 0 ? 1 : -1;
    const auto next = FixedPageLayout::move(page, wxDetail, dragHoriz, dragSign);
    if (!next.allowed) return;
    dragTarget = next.page; dragWeatherDetail = next.detail;
    if (!slidePrepare(dragTarget, dragWeatherDetail)) return;
    dragging = true;
    dragP = 0; dragV = 0; dragT = now;
  }
  float p = (dragHoriz ? dx : dy) * dragSign;
  if (p < 0) p = 0;
  float dt = now - dragT;
  if (dt > 0) dragV = dragV * 0.5f + ((p - dragP) / dt) * 0.5f;
  dragP = p; dragT = now;
  slideCompose((int)p);
}

// 松手：拖过 20% 或者快速短划 → 顺势滑完；否则弹回
void dragEnd() {
  if (!dragging) return;
  int full = dragHoriz ? LCD_WIDTH : LCD_HEIGHT;
  bool go = dragP > full * 0.2f || (dragV > 0.25f && dragP > 20);
  if (dragV < -0.35f) go = false;                       // 往回甩：取消
  float target = go ? full : 0;
  float left = fabsf(target - dragP);
  int ms = 140 + (int)(260 * left / full);
  if (go && dragV > 0.5f) ms = max(140, (int)(ms * 0.75f));   // 甩得快就滑得快
  slideAnimate(dragP, target, ms);
  if (go) slideCommit(); else slideCancel();
}

// 来电等情况：直接放弃拖动
void dragAbort() {
  if (!dragging) return;
  sliding = false; dragging = false;
  if (page == 2) musicDirty = true; else if (page == 1) wxDirty = true; else if (inNav) navDirty = true;
}

// 将触摸点换算到画布坐标，按钮使用较大的点按范围。
int musicButtonAt(int x, int y) {
  float dx = x - CX, dy = y - CX;
  touchVectorToCanvas(dx, dy);
  x = lroundf(CX + dx); y = lroundf(CX + dy);
  for (int i = 0; i < 3; i++) {
    const int bx = CX + (i - 1) * MUSIC_SKIP_OFFSET;
    const int by = i == 1 ? MUSIC_COVER_Y : MUSIC_SKIP_Y;
    const int radius = i == 1 ? MUSIC_PLAY_RADIUS + 7 : MUSIC_SKIP_RADIUS;
    if ((x - bx) * (x - bx) + (y - by) * (y - by) <= radius * radius) return i;
  }
  return -1;
}

void musicTap(int x, int y) {
  if (dragging || page != 2 || callOn || pairOn || !bleConnected || !bleAuthed) return;
  int button = musicButtonAt(x, y);
  if (hidMusicMode) {
    if (button < 0) return;
    bool hidReady = hidMediaReady();
    if (!hidReady && !appleMedia.controlReady(button)) { musicAck = 7; musicAckUntil = millis() + 2500; musicDirty = true; return; }
    if (hidTapAt && millis() - hidTapAt < 120) return;
    hidTapAt = millis();
    if (!hidReady) {
      musicAck = appleMedia.control(button) ? 11 : 10; musicAckUntil = millis() + 2500; musicDirty = true; return;
    }
    if (!hidPulses.enqueue(button)) { musicAck = 8; musicAckUntil = millis() + 2500; musicDirty = true; }
    return; // no T,M,P/T/N: do not also control Apple Music through the App
  }
  if (button < 0 || !musicHave) {
    pendingEvt = String("T,M,H,") + x + "," + y + "," + button;
    return;
  }
  pendingEvt = String("T,M,") + (button == 0 ? "P" : button == 1 ? "T" : "N") + "," + x + "," + y + "," + button;
  musicAck = 1; musicAckUntil = millis() + 2500; musicDirty = true;
}

// 固定页面不因导航距离自动跳转；音乐回执照常刷新。
void musicTick() {
  if (musicAckUntil && (long)(millis() - musicAckUntil) >= 0) {
    if (musicAck == 1) { musicAck = 4; musicAckUntil = millis() + 2500; }
    else { musicAck = 0; musicAckUntil = 0; }
    musicDirty = true;
  }
  if (page != 2 || callOn || pairOn || sliding) return;
  static int64_t lastClockMinute = -2;
  const int64_t clockMinute = homeClock.minuteKey(millis());
  if (musicDirty || lastClockMinute != clockMinute) {
    musicDirty = false; lastClockMinute = clockMinute; drawMusic();
  }
}

// 天气列共享请求和数据；保持用户手动选中的页面。
void weatherTick() {
  if (callOn || pairOn || sliding) return;
  const bool home = page == 0 && onWaitScreen && !inNav && !fxOn;
  if (!home && page != 1) return;
  const unsigned long now = millis();
  if (bleConnected && bleAuthed && !pendingEvt.length() &&
      (!wxHave || now - wxAt > 15UL * 60 * 1000) && (!wxAskAt || now - wxAskAt >= 30000)) {
    pendingEvt = "T,W"; wxAskAt = now;
  }
  if (wxDirty) {
    wxDirty = false;
    if (home) drawHomeWeather(); else drawWeather();
  }
}

void drawStaleOverlay() {
  drawRedRing();
  printCentered("NO DATA", CX, 412, 3, C_RED);
  needFlush = true;
}
