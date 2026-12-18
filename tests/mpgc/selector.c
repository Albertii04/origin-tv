// Feed the Swift bridge deterministic replies without contacting a tracker.
#include "platform/iphone/Selector.h"
#include "platform/tvos/Probe.h"
#include "core/sbengine.h"
#include <assert.h>
#include <stdio.h>
#include <string.h>
#include <unistd.h>

static int opened, removed, replies[MP_PROBES], available;
static int add(const char *magnet, const char *hash) { ++opened; return 0; }
static void discard(const char *hash) { ++removed; }
static int files(const char *hash, sbe_file *f, int cap) {
  strcpy(f->path, "film.mkv");
  f->size = 4000000000;
  return 1;
}
static int stream(const char *hash, uint32_t index, char *url, int cap) {
  snprintf(url, cap, "%c", hash[39]);
  return 1;
}
const sbe_api *sbe_get(void) {
  static const sbe_api api = {.open=add, .files=files, .stream=stream, .remove=discard};
  return &api;
}
void mp_sample_start(int lane, const char *url, const char *pri, const char *fb) {
  assert(!strcmp(pri,"spa"));
  replies[lane] = available & (1 << (*url-'0')) ? MP_CASTILIAN : MP_UNAVAILABLE;
}
int mp_sample_result(int lane) { return replies[lane]; }
void mp_sample_cancel(int lane) { replies[lane] = 0; }

static void check(int batch, int mask, int expected) {
  assert(mp_selection_begin(8,"film","spa",120,0));
  available = mask;
  opened = removed = 0;
  for (int i=1;i<=8;i++) {
    char url[96], title[96];
    snprintf(url,sizeof url,"p2p://%040d/0",batch*10+i);
    snprintf(title,sizeof title,"Film %d %dp Castellano WEB-DL 4 GB seeds: %d",i,i<=4?1080:720,501-i);
    mp_selection_add(i-1,url,"",title,"",0,-1);
  }
  int result=-1;
  for (int i=0;i<20 && result==-1;i++) {
    result=mp_selection_poll();
    usleep(80000);
  }
  assert(result==expected);
  mp_selection_cancel();
  assert(removed==opened-1);
}
int main(void) {
  assert(mp_spanish_track("es-ES","") > mp_spanish_track("spa",""));
  assert(mp_spanish_track("spa","Castellano") > mp_spanish_track("spa","Latino"));
  assert(mp_spanish_track("es_MX","") < mp_spanish_track("spa",""));
  assert(mp_spanish_track("eng","") < 0);
  check(1, (1<<1)|(1<<3)|(1<<5), 0);
  check(2, 1<<8, 7);
  assert(opened==8);
  assert(mp_selection_begin(3,"film","spa",120,0));
  mp_selection_add(0,"https://example.org/a","2160p Latino","","",0,-1);
  mp_selection_add(1,"https://example.org/b","1080p Castellano","","",0,-1);
  mp_selection_add(2,"https://example.org/c","720p Castellano","","",0,-1);
  assert(mp_selection_poll()==1);
  mp_selection_cancel();
  assert(mp_selection_begin(1,"film","spa",120,0));
  mp_selection_add(0,"https://example.org/a","2160p Latino","","",0,-1);
  assert(mp_selection_poll()==-2);
  mp_selection_cancel();
  puts("iPhone selector passed: quality, eighth candidate, cleanup");
}
