#pragma once

// Horizontal: music, home/navigation, focus, weather.
// From home: swipe down for gauge. Reverse the gesture to return.
// Rain/alerts stay above/below weather.
// sign is the corrected finger movement (negative reveals the next page).
namespace FixedPageLayout {
constexpr int gaugePage = 3;
constexpr int clockPage = 4, petPage = 5, focusPage = 6;
constexpr int horizontalPages[] = {2, 0, focusPage, 1};
constexpr int horizontalCount = 4;
inline int horizontalIndex(int page) {
  for (int i = 0; i < horizontalCount; ++i) if (horizontalPages[i] == page) return i;
  return -1;
}
struct Target { int page; int detail; bool allowed; };
inline Target move(int page, int detail, bool horizontal, int sign) {
  Target none{page, detail, false};
  if (sign != -1 && sign != 1) return none;
  if (horizontal) {
    const int index = horizontalIndex(page);
    if (index < 0 || (page == 1 && detail != 0)) return none;
    const int next = index + (sign < 0 ? 1 : -1);
    if (next >= 0 && next < horizontalCount) return {horizontalPages[next], 0, true};
    return none;
  }
  if (page == 0 && sign > 0) return {gaugePage, 0, true};
  if (page == gaugePage && sign < 0) return {0, 0, true};
  if (page != 1) return none;
  if (detail == 0) return {1, sign > 0 ? 1 : 2, true};
  if (detail == 1 && sign < 0) return {1, 0, true};
  if (detail == 2 && sign > 0) return {1, 0, true};
  return none;
}
inline Target buttonMove(int page, int detail, bool horizontal) {
  if (horizontal) {
    if (page == gaugePage) return {0, 0, true};
    if (page == 1 && detail != 0) return {1, 0, true};
    const int index = horizontalIndex(page);
    return index >= 0 ? Target{horizontalPages[(index + 1) % horizontalCount], 0, true}
                      : Target{page, detail, false};
  }
  if (page == 1) return {1, (detail + 1) % 3, true};
  if (page == 0) return {gaugePage, 0, true};
  if (page == gaugePage) return {0, 0, true};
  return {page, detail, false};
}
inline int weatherRow(int detail) { return detail == 1 ? 0 : detail == 2 ? 2 : 1; }
}
