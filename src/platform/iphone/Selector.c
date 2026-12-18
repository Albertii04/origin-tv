// Adapt a completed list from Swift to the same decision and probe loop used on tvOS.
// As on tvOS, all entry points are called on the main thread.
#define MP_PHONE_SELECTOR 1
#define SB_BEST_PURE 1
#include "Selector.h"
#include "core/sbengine.h"
#include "core/p2p.h"
#include "core/subs.h"
#include <time.h>
static double app_now(void) { return clock_gettime_nsec_np(CLOCK_UPTIME_RAW) / 1e9; }
static int capsTrusted;
#include "core/best.c"
#include "core/Magnet.inc"
extern const sbe_api *sbe_get(void);
static const sbe_api *E;
static double idleSince;
static int relocating;
#define ENG_ON 1
#define ENG_OFF 0
#define ENG_FAILED -1
#define ENG() (E ? ENG_ON : ENG_FAILED)
#define now_s app_now
static int ensure_engine(void) { return !E; }
#include "core/StreamProbes.inc"

static double speed;
static int selected;
static const TvCaps capabilities = {2160,1,1,0,1,1,0,0};
const TvCaps *best_caps(void) { return &capabilities; }
double best_net_mbps(void) { return speed; }
int p2p_available(void) { return E != NULL; }
const char *T(const char *text) { return text; }
const char *T1(const char *text,const char *key,const char *value) { return text; }
static int ci_has(const char *s,const char *part) { return strcasestr(s,part)!=NULL; }
#include "core/StreamLimit.inc"

static void picked(const Stream *s,const BestRate *r,void *ud) {
  selected = s ? (int)s->addonKey-1 : -2;
}
void mp_selection_cancel(void) {
  flow_end();
  memset(&F,0,sizeof F);
}
int mp_selection_begin(int count,const char *video,const char *language,int minutes,double mbps) {
  mp_selection_cancel();
  if (count<=0) return 0;
  F.all=calloc(count,sizeof(Stream));
  F.place=calloc(count,sizeof(int));
  if (!F.all || !F.place) { mp_selection_cancel(); return 0; }
  E=sbe_get();
  selected=-1;
  speed=mbps;
  F.cb=picked;
  F.n=F.placeCap=count;
  F.dur=minutes>0 ? minutes : 90;
  F.on=F.done=1;
  F.t0=app_now();
  snprintf(F.vid,sizeof F.vid,"%s",video);
  snprintf(F.langs.pri,sizeof F.langs.pri,"%s",language);
  best_order_for("lang","",&F.ord);
  best_set_order(&F.ord);
  return 1;
}
void mp_selection_add(int index,const char *url,const char *name, const char *title,
                      const char *filename, double bytes, int cached) {
  if(index<0 || index>=F.n || strlen(url)>=sizeof F.all[0].url) return;
  Stream *s=&F.all[index];
  s->addonKey=index+1;
  s->p2p=!strncmp(url,"p2p://",6);
  strcpy(s->url,url);
  snprintf(s->name,sizeof s->name,"%s",name);
  snprintf(s->title,sizeof s->title,"%s",title);
  snprintf(s->filename,sizeof s->filename,"%s",filename);
  s->size = bytes > 0 && bytes < 1e14 ? bytes : 0;
  if (!s->p2p) {
    s->debridVerified = cached >= 0;
    s->cache = cached < 0 ? best_stream_cache_label(name,title)
                          : cached ? STREAM_CACHE_READY : STREAM_CACHE_PENDING;
  }
  F.place[index]=index;
}
int mp_selection_poll(void) {
  if(F.on && app_now()-F.t0 >= MP_CHECK_SECONDS) {
    mp_selection_cancel();
    return -2;
  }
  if(F.on && !F.fin) decide(1);
  if(checks.items) checks_tick(app_now());
  return selected;
}

int mp_spanish_track(const char *language, const char *title) {
  int voice = mp_voice(language, title);
  if (subs_lang_match(language, "spa")) return voice;
  if ((!*language || !strcmp(language, "und")) && voice == 2) return 2;
  return -1;
}
