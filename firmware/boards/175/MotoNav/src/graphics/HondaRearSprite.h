#pragma once
#include <cmath>
#include "../../resources/HondaNWGRearPixel.h"

namespace HondaRearSprite {
// Inverse mapping avoids holes between rotated pixels. Positive lean tilts
// the top of the scooter right; the rear tire contact stays on the baseline.
template <typename Span>
void draw(int contactX, int contactY, float angle, Span span) {
  if (!std::isfinite(angle)) angle = 0;
  angle = fmaxf(-60.0f, fminf(60.0f, angle));
  const float r = angle * 0.01745329252f, c = cosf(r), s = sinf(r);
  constexpr int scale = 2;
  constexpr int radius = 135;
  for (int y = -radius; y <= NWG_REAR_W; ++y) {
    int start = -radius;
    uint8_t previous = 0;
    for (int x = -radius; x <= radius + 1; ++x) {
      const int sx = (int)floorf((c*x + s*y)/scale + NWG_REAR_W/2.0f);
      const int sy = (int)floorf((-s*x + c*y)/scale + NWG_REAR_H);
      uint8_t p = 0;
      if (x <= radius && sx >= 0 && sx < NWG_REAR_W && sy >= 0 && sy < NWG_REAR_H) {
        const uint8_t packed = NWG_REAR_PIXELS[sy*(NWG_REAR_W/2) + sx/2];
        p = (sx & 1) ? packed & 15 : packed >> 4;
      }
      if (p != previous) {
        if (previous) span(contactX+start, contactY+y, x-start, NWG_REAR_PALETTE[previous]);
        start = x;
        previous = p;
      }
    }
  }
}
}
