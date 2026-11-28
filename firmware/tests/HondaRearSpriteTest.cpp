#include <cassert>
#include <cmath>
#include <cstdio>
#include <vector>
#include "../boards/175/MotoNav/src/graphics/HondaRearSprite.h"
struct Pixel { int x,y; uint16_t color; };
std::vector<Pixel> render(float angle) {
  std::vector<Pixel> result;
  HondaRearSprite::draw(233,292,angle,[&](int x,int y,int w,uint16_t c) {
    assert(w>0);
    for(int i=0;i<w;++i)result.push_back({x+i,y,c});
  });
  return result;
}
float lightCenter(float angle) {
  float sum=0;int n=0;
  for(auto p:render(angle)) if(p.color==NWG_REAR_PALETTE[12]) {sum+=p.x;++n;}
  assert(n>0);return sum/n;
}
int main() {
  for(int angle=-60;angle<=60;++angle) {
    auto pixels=render(angle);assert(pixels.size()>1500);
    for(auto p:pixels) {
      assert(p.x>45 && p.x<421 && p.y>=128 && p.y<306);
      // Artwork cannot cover either extrema card or the live/peak G cards.
      assert(!(p.y<=181 && ((p.x>=59&&p.x<=157)||(p.x>=309&&p.x<=407))));
    }
  }
  assert(lightCenter(-30)<lightCenter(0));
  assert(lightCenter(30)>lightCenter(0));
  auto same=[](float a,float b) {
    auto x=render(a),y=render(b);assert(x.size()==y.size());
    for(size_t i=0;i<x.size();++i)assert(x[i].x==y[i].x && x[i].y==y[i].y && x[i].color==y[i].color);
  };
  same(90,60);same(-90,-60);same(NAN,0);
  puts("PASS: signed lean, artwork bounds, no card overlap, clamp and invalid-angle handling");
}
