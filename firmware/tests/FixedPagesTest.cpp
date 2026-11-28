#ifdef NDEBUG
#undef NDEBUG
#endif
// Executes the production page rendering and gestures using an in-memory display.
#include <algorithm>
#include <cassert>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <iomanip>
#include <sstream>
#include <string>
#include <vector>
using std::min; using std::max;
struct String : std::string {
  using std::string::string; using std::string::operator=;
  String()=default; String(const std::string& s):std::string(s){}
  String(int n):std::string(std::to_string(n)){}
  String(unsigned n):std::string(std::to_string(n)){}
  String(float n,int places):std::string(format(n,places)){}
  static std::string format(double n,int p){std::ostringstream s;s<<std::fixed<<std::setprecision(p)<<n;return s.str();}
  void toCharArray(char* b,size_t n)const{if(n){std::strncpy(b,c_str(),n);b[n-1]=0;}}
  int toInt()const{return std::atoi(c_str());}
};
String operator+(const std::string& s,int n){return String(s+std::to_string(n));}
constexpr float PI=3.14159265358979323846f;
constexpr int LCD_WIDTH=466,LCD_HEIGHT=466,CX=233;
constexpr int MALLOC_CAP_SPIRAM=1;
constexpr uint16_t C_BLACK=0,C_CYAN=0x07ff,C_WHITE=0xffff,C_GREY=0x8410,C_ORANGE=0xfd20,C_RED=0xf800;
constexpr uint16_t C_TRACK=0x2945,C_GREEN=0x07e0,C_YELLOW=0xf623;
template<class T> T constrain(T n,T lo,T hi){return min(hi,max(lo,n));}
uint32_t fakeNow=100;
unsigned long millis(){fakeNow+=5;return fakeNow;}
void* heap_caps_malloc(size_t n,int){return std::malloc(n);}
void xSemaphoreGive(int){}
int flushDone=0;
struct Canvas {
  uint16_t pixels[466*466]{};
  void fillScreen(uint16_t c){std::fill(pixels,pixels+466*466,c);}
  uint16_t* getFramebuffer(){return pixels;}
  void drawPixel(int x,int y,uint16_t c){if(x>=0&&x<466&&y>=0&&y<466)pixels[y*466+x]=c;}
  void fillRect(int x,int y,int w,int h,uint16_t c){for(int j=y;j<y+h;j++)for(int i=x;i<x+w;i++)drawPixel(i,j,c);}
  void fillRoundRect(int x,int y,int w,int h,int,uint16_t c){fillRect(x,y,w,h,c);}
  void drawCircle(int,int,int,uint16_t){}
  void drawRoundRect(int,int,int,int,int,uint16_t){}
  void drawFastHLine(int x,int y,int w,uint16_t c){fillRect(x,y,w,1,c);}
  void drawLine(int,int,int,int,uint16_t){}
  void fillTriangle(int ax,int ay,int bx,int by,int cx,int cy,uint16_t c){
    for(int y=min({ay,by,cy});y<=max({ay,by,cy});y++)for(int x=min({ax,bx,cx});x<=max({ax,bx,cx});x++){
      int a=(x-ax)*(by-ay)-(y-ay)*(bx-ax),b=(x-bx)*(cy-by)-(y-by)*(cx-bx),d=(x-cx)*(ay-cy)-(y-cy)*(ax-cx);
      if((a>=0&&b>=0&&d>=0)||(a<=0&&b<=0&&d<=0))drawPixel(x,y,c);
    }
  }
} canvas;
Canvas* gfx=&canvas;
struct Text {std::string value;int y;};
std::vector<Text> text;
void printCentered(const std::string& s,int x,int y,int,uint16_t c){
  text.push_back({s,y});
  if(!s.empty()) canvas.drawPixel(x,y,c);
}
void drawTextImg(int slot,int y,uint8_t,int=LCD_WIDTH,int=255){text.push_back({"bitmap-slot-"+std::to_string(slot),y});}
void aaDisc(float x,float y,float r,uint16_t c){for(int j=(int)(y-r);j<=y+r;j++)for(int i=(int)(x-r);i<=x+r;i++)if((i-x)*(i-x)+(j-y)*(j-y)<=r*r)canvas.drawPixel(i,j,c);}
void drawStatus(uint16_t = C_BLACK){}
uint16_t blend565(uint16_t base,uint16_t,int){return base;}
void drawRedRing(){}
void flushWait(){}
void flushAsync(){}
void drawNavFrame(){text.push_back({"navigation",0});}
bool frameIsMap=false,bleConnected=true,bleAuthed=true,needFlush=false;
bool inNav=true,cruiseOn=false,callOn=false,pairOn=false,fxOn=false,wxDirty=false;
int navDist=120;
bool musicDirty=false,musicHave=false,musicPlaying=false,hidMusicMode=false,musicLyrics=false,navDirty=false;
int musicAck=0,musicPressed=-1;
unsigned long musicAckUntil=0,hidTapAt=0;
String pendingEvt,navDir="L";
float rotCosF=1,rotSinF=0;
bool rotFree=false; int screenRot=0;
uint16_t* fbBuf[2]={nullptr,nullptr}; uint16_t* flushSrc=nullptr;
constexpr int MUSIC_COVER_SLOT=13, IMG_SLOTS=14, IMG_MAX=8192;
struct TextImg {
  uint8_t *show=nullptr, *recv=nullptr;
  uint16_t showW=0, recvW=0, recvChunk=0;
  uint8_t showH=0, recvH=0, recvParts=0;
  int recvId=-1;
  uint32_t recvMask=0;
} imgs[IMG_SLOTS];
uint32_t lyricImageGeneration=0;
uint16_t lyricImageTitleRevision=0, lyricImageArtistRevision=0;
bool coverMatches=false;
bool musicCoverMatchesAMS(){return coverMatches;}
struct {
  bool available=false;
  struct {bool known=false;int state=0;double elapsed=0,rate=1;} playback;
  unsigned long playbackAt=0;
  uint32_t generation=0;
  struct {String text; uint16_t revision=0;} values[4];
  int controlMask(){return 0;} bool controlReady(int){return false;} bool control(int){return false;}
} appleMedia;
namespace AppleMediaData { double duration(const char* value){return std::atof(value);} }
bool hidMediaReady(){return false;}
struct {bool enqueue(int){return true;}} hidPulses;
uint32_t lastBulkActivityMs=0;
#include "../boards/175/MotoNav/src/protocol/TextBitmapReceiver.h"
#include "../boards/175/MotoNav/src/pages/HomePage.h"
void drawGaugePage(){onWaitScreen = false;drawDialBackground(0,0,LCD_WIDTH,LCD_HEIGHT);drawPageDots();}
#include "../boards/175/MotoNav/src/pages/WeatherPage.h"
// Preferences stand-in keeps rendering tests independent of a physical ESP32.
struct Preferences {
  bool begin(const char*,bool){return true;}
  uint8_t getUChar(const char*,uint8_t fallback){return fallback;}
  uint16_t getUShort(const char*,uint16_t fallback){return fallback;}
  bool getBool(const char*,bool fallback){return fallback;}
  size_t putUChar(const char*,uint8_t){return 1;}
  size_t putUShort(const char*,uint16_t){return 2;}
  size_t putBool(const char*,bool){return 1;}
  void end(){}
};
void touchVectorToCanvas(float&,float&);
#include "../boards/175/MotoNav/src/pages/DesktopPages.h"
#include "../boards/175/MotoNav/src/pages/PageNavigation.h"

void reset(int p=0,int detail=0){
  page=p;wxDetail=detail;dragging=false;sliding=false;dragV=0;pageAt=fakeNow;
  text.clear();wxDirty=false;musicDirty=false;pendingEvt="";
}
void swipe(int dx,int dy,bool finish=true){
  dragMove(-dx,-dy,millis()); // The hardware has both axis flips enabled.
  if(finish)dragEnd();
}
bool has(const std::string& value){for(const auto& s:text)if(s.value==value)return true;return false;}

void checkHomeFooter(uint16_t statusColor){
  assert(page==0 && onWaitScreen && !sliding);
  assert(canvas.pixels[321*LCD_WIDTH+CX]==statusColor);
  assert(canvas.pixels[430*LCD_WIDTH+CX]==dialBackgroundAt(430));
  assert(canvas.pixels[432*LCD_WIDTH+CX]==dialBackgroundAt(432));
  assert(canvas.pixels[444*LCD_WIDTH+CX-20]==C_WHITE); // Selected page dot
  assert(canvas.pixels[(CX+18)*LCD_WIDTH+438]==0x4208);
  assert(canvas.pixels[CX*LCD_WIDTH+438]==C_WHITE);
}

int main(){
  // Every adjacent transition is reversible; outside edges are immovable.
  reset();swipe(350,0);assert(page==2);
  swipe(-350,0);assert(page==0);
  swipe(-350,0);assert(page==FixedPageLayout::focusPage);
  swipe(-350,0);assert(page==FixedPageLayout::petPage);
  swipe(-350,0);assert(page==1&&wxDetail==0);
  swipe(0,350);assert(page==1&&wxDetail==1);
  swipe(0,350);assert(page==1&&wxDetail==1&&!dragging);
  swipe(350,0);assert(page==1&&wxDetail==1&&!dragging);
  swipe(0,-350);assert(page==1&&wxDetail==0);
  swipe(0,-350);assert(page==1&&wxDetail==2);
  swipe(0,-350);assert(page==1&&wxDetail==2&&!dragging);
  swipe(0,350);assert(page==1&&wxDetail==0);
  swipe(350,0);assert(page==FixedPageLayout::petPage);
  swipe(350,0);assert(page==FixedPageLayout::focusPage);
  swipe(350,0);assert(page==0);
  swipe(0,-350);assert(page==FixedPageLayout::clockPage);
  swipe(0,-350);assert(page==FixedPageLayout::clockPage&&!dragging);
  swipe(350,0);assert(page==FixedPageLayout::clockPage&&!dragging);
  swipe(0,350);assert(page==0);
  // The gauge can be opened without ending the route and returns to navigation.
  swipe(0,350);assert(page==FixedPageLayout::gaugePage&&inNav&&!onWaitScreen);
  text.clear();navDirty=false;
  swipe(0,-350);assert(page==0&&inNav&&navDirty&&has("navigation"));
  reset(2);swipe(350,0);assert(page==2&&!dragging);
  swipe(0,350);assert(page==2&&!dragging);

  // Hardware keys can wrap around the page group and share normal page entry events.
  reset();wxHave=false;
  assert(switchPageWithButton(true)&&page==FixedPageLayout::focusPage);
  assert(switchPageWithButton(true)&&page==FixedPageLayout::petPage);
  assert(switchPageWithButton(true)&&page==1&&wxDetail==0&&pendingEvt=="T,W");
  assert(switchPageWithButton(false)&&page==1&&wxDetail==1);
  assert(switchPageWithButton(false)&&page==1&&wxDetail==2);
  assert(switchPageWithButton(false)&&page==1&&wxDetail==0);
  assert(switchPageWithButton(true)&&page==2&&pendingEvt=="T,M,Q");
  assert(!switchPageWithButton(false)&&page==2);
  assert(switchPageWithButton(true)&&page==0&&inNav);
  assert(switchPageWithButton(false)&&page==FixedPageLayout::clockPage&&inNav);
  assert(switchPageWithButton(false)&&page==FixedPageLayout::gaugePage&&inNav);
  assert(switchPageWithButton(false)&&page==0&&inNav);

  // A shorter deliberate drag commits, while small touch jitter does not start one.
  reset();swipe(0,8);assert(page==0&&!dragging);
  swipe(0,100);assert(page==FixedPageLayout::gaugePage);
  reset(2);swipe(-20,0);assert(page==2&&!dragging);
  swipe(-26,0,false);assert(dragging);
  dragV=0;dragEnd();assert(page==2&&!sliding);

  // Preparing and cancelling a vertical drag must not change the actual detail.
  reset(1,0);swipe(0,24,false);assert(dragging&&wxDetail==0);
  dragV=0;dragEnd();assert(page==1&&wxDetail==0&&!sliding);
  reset(1,1);swipe(0,-80,false);dragAbort();assert(page==1&&wxDetail==1);

  // New warnings and screen taps never steal the selected weather page.
  reset(1,1);wxHave=true;
  parseWeatherExtra("#WX,42,1,3,2,123,0,40");assert(wxDetail==1&&wxDirty);
  weatherTap();assert(wxDetail==1);
  reset(1,0);parseWeatherExtra("#WX,42,2,4,2,124,0,40");assert(wxDetail==0);

  // Near a turn and after 15 seconds: user-selected pages remain visible.
  reset(2);fakeNow+=90000;musicTick();assert(page==2);
  reset(1,2);fakeNow+=90000;weatherTick();assert(page==1&&wxDetail==2);

  // Missing weather data retains the selected page and never invents no-rain.
  wxExtra=false;wxHave=false;reset(1,1);drawWeather();
  assert(has("RAIN / AIR")&&has("RAIN DATA UNAVAILABLE")&&!has("WEATHER"));
  reset(1,2);drawWeather();assert(has("ALERT DATA UNAVAILABLE"));
  wxExtra=true;wxHave=true;wxRainN=2;wxRain[0]=-1;wxRain[1]=-1;
  reset(1,1);drawWeather();assert(has("RAIN DATA UNAVAILABLE"));
  wxRain[0]=0;wxRain[1]=0;reset(1,1);drawWeather();
  assert(has("NEXT 2H  MAX 0.00 mm/5m"));
  wxRain[1]=40;reset(1,1);drawWeather();assert(has("NEXT 2H  MAX 0.40 mm/5m"));
  wxHave=false;wxExtra=false;reset(1,0);drawWeather();assert(has("WEATHER"));

  // Returning from music or cancelling a swipe preserves the home footer.
  inNav=false;
  reset();
  swipe(0,350);assert(page==FixedPageLayout::gaugePage&&!onWaitScreen);
  assert(canvas.pixels[(CX-18)*LCD_WIDTH+438]==C_WHITE);
  assert(canvas.pixels[CX*LCD_WIDTH+438]==0x4208);
  swipe(-350,0);assert(page==FixedPageLayout::gaugePage);
  swipe(0,-350);assert(page==0&&onWaitScreen);
  reset(2);drawMusic();
  swipe(350,0);assert(page==2&&!dragging);
  drawWaiting(WAIT_READY);
  swipe(-350,0);
  checkHomeFooter(0x6EAB);
  swipe(-40,0,false);assert(sliding);
  dragV=0;dragEnd();
  checkHomeFooter(0x6EAB);
  assert(homeClock.receive("#TIME,1577836800,0",fakeNow));
  drawHomeClock();
  assert(has("00:00"));
  assert(canvas.pixels[70*LCD_WIDTH+CX]==C_WHITE);
  assert(canvas.pixels[80*LCD_WIDTH+CX]==dialBackgroundAt(80));
  checkHomeFooter(0x6EAB);
  pendingEvt="";wxAskAt=0;
  weatherTick();assert(pendingEvt=="T,W");
  parseWeather("#W,10,3,21:07,H,0");
  weatherTick();
  assert(has("bitmap-slot-3") && has("3"));
  checkHomeFooter(0x6EAB);

  // The home preview may have been rendered before the phone disconnected.
  swipe(350,0);assert(page==2);
  swipe(-350,0,false);assert(sliding);
  bleConnected=false;bleAuthed=false;drawWaiting(WAIT_NOLINK);
  dragEnd();
  checkHomeFooter(DIAL_MUTED);

  // Phone offline, no weather data: all five positions still remain accessible.
  bleConnected=false;bleAuthed=false;reset();swipe(-350,0);swipe(-350,0);swipe(-350,0);swipe(0,-350);
  assert(page==1&&wxDetail==2);swipe(0,350);swipe(350,0);swipe(350,0);swipe(350,0);swipe(350,0);assert(page==2);

  // Timer touch targets use the same rotation transform as navigation.
  reset(FixedPageLayout::focusPage); focusTimer.reset();
  drawDesktopFocus();assert(has("25:00")&&has("START"));
  desktopTap(CX+68, LCD_HEIGHT-390);assert(focusTimer.running);
  swipe(-350,0);assert(page==FixedPageLayout::petPage);
  const auto before=focusTimer.remainingMs;
  fakeNow+=61000;desktopTick();assert(focusTimer.remainingMs<before-60000&&focusTimer.keepAwake());
  // Pairing/call/slide overlays suppress animation, but do not suspend the timer.
  callOn=true;fakeNow+=60000;desktopTick();callOn=false;
  assert(focusTimer.remainingMs<before-120000);
  swipe(350,0);assert(page==FixedPageLayout::focusPage);
  desktopTap(CX+68,LCD_HEIGHT-390);assert(!focusTimer.running);
  const auto paused=focusTimer.remainingMs;
  fakeNow+=60000;desktopTick();assert(focusTimer.remainingMs==paused);
  desktopTap(CX+68,LCD_HEIGHT-390);assert(focusTimer.running);
  fakeNow+=FocusTimer::focusMs;desktopTick();
  assert(focusTimer.completed&&focusTimer.sessions==1&&has("NICE WORK!"));
  // Previewing a page must not acknowledge completion or start another session.
  renderPage(0,0);renderPage(FixedPageLayout::focusPage,0);
  assert(focusTimer.completed&&!focusTimer.running);
  desktopTap(CX+68,LCD_HEIGHT-390);assert(focusTimer.resting&&focusTimer.running);
  desktopTap(CX-68,LCD_HEIGHT-390);assert(!focusTimer.keepAwake()&&!focusTimer.resting);
  // In a 90-degree rotated display, inverse-map the start button to raw touch.
  screenRot=1;
  desktopTap(CX+157,CX+68);assert(focusTimer.running);
  screenRot=0;focusTimer.reset();
  reset(FixedPageLayout::clockPage);drawDesktopClock();assert(has("DESK BUDDY"));
  desktopTap(CX,CX);assert(clockReact);
  desktopInit();reset(FixedPageLayout::petPage);
  const auto food=desktopPet.food;
  desktopTap(CX+98,LCD_HEIGHT-395);assert(desktopPet.food>food);
  drawDesktopPet();assert(has("PIKACHU"));

  // Album art is color and only becomes visible after every verified-size packet arrives.
  uint8_t shown[256]{}, received[256]{};
  TextImg &cover=imgs[MUSIC_COVER_SLOT];
  cover.show=shown;cover.recv=received;
  auto sendCoverPart=[](int part,int offset){
    std::vector<uint8_t> packet{ 'B', MUSIC_COVER_SLOT, 1, (uint8_t)part, 2, 16, 0, 16, (uint8_t)offset, 0 };
    packet.resize(138, 0xE0);
    handleBitmap(packet.data(), (int)packet.size());
  };
  sendCoverPart(1,128);assert(!cover.showW);
  sendCoverPart(0,0);
  sendCoverPart(1,127);assert(!cover.showW);
  sendCoverPart(1,128);assert(cover.showW==16);
  bleConnected=bleAuthed=musicHave=true;
  reset(2);drawMusic();
  assert(canvas.pixels[MUSIC_COVER_Y*LCD_WIDTH+CX-64]==C_RED);
  assert(musicButtonAt(CX,LCD_HEIGHT-MUSIC_COVER_Y)==1);
  assert(musicButtonAt(CX+MUSIC_SKIP_OFFSET,LCD_HEIGHT-MUSIC_SKIP_Y)==0);
  assert(musicButtonAt(CX-MUSIC_SKIP_OFFSET,LCD_HEIGHT-MUSIC_SKIP_Y)==2);
  hidMusicMode=musicLyrics=appleMedia.available=coverMatches=true;
  appleMedia.values[3].text="240";
  appleMedia.playback.known=true;
  appleMedia.playback.elapsed=60;
  imgs[12].showW=16;
  drawMusic();
  assert(has("1:00 / 4:00") && has("bitmap-slot-12"));
  coverMatches=false;
  imgs[12].showW=0;
  musicAck=4;
  reset(2);drawMusic();
  assert(canvas.pixels[MUSIC_COVER_Y*LCD_WIDTH+CX-64]==DIAL_PANEL);
  assert(canvas.pixels[421*LCD_WIDTH+CX]==dialBackgroundAt(421));
  assert(std::none_of(text.begin(),text.end(),[](const Text& item){return item.y>=382;}));
  std::puts("PASS: fixed pages, gestures, home footer, music layout, offline access, and weather states");
}
