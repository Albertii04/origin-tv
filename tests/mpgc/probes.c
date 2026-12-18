/* Drive the production ranker and probe queue with an engine that never uses the network. */
#define main origin_test_main
#include "../best/early_flow_test.c"
#undef main

static int laneID[MP_PROBES], outcome[12], live, maximum, kept, opened;
int mp_probe_open(int slot, const char *url) {
  assert(!laneID[slot]);
  laneID[slot] = atoi(url + 6);
  assert(laneID[slot] > 0 && laneID[slot] < 12);
  ++opened;
  if (++live > maximum)
    maximum = live;
  return 1;
}
void mp_probe_close(int slot, int keep) {
  assert(laneID[slot]);
  if (keep)
    kept = laneID[slot];
  laneID[slot] = 0;
  --live;
}
int mp_probe_poll(int slot, const char *pri, const char *fb) {
  assert(*pri && !*fb);
  return outcome[laneID[slot]];
}
static void offer_title(int number, int height) {
  StreamGroup g = {0};
  g.items = calloc(1, sizeof(Stream));
  g.n = g.items->p2p = 1;
  snprintf(g.items->url, sizeof g.items->url, "p2p://%040d/0", number);
  snprintf(g.items->title, sizeof g.items->title, "Film %d %dp Castellano WEB-DL 4 GB seeds: %d", number, height, 501-number);
  on_part(&g, 0, (void *)(uintptr_t)1);
}
static void begin(void) {
  start("200");
  nSkipped = 0;
  memset(badAudio, 0, sizeof badAudio);
  memset(outcome, 0, sizeof outcome);
  kept = maximum = opened = 0;
  p2pOk = 1;
  want_lang("spa", 0);
  want_order("lang", "");
  strcpy(F.vid, "title");
  for (int i = 1; i <= 8; ++i)
    offer_title(i, i <= 4 ? 1080 : 720);
  offer_title(1, 720); // Another channel lists the same file below the first four probes.
  on_done(9, (void *)(uintptr_t)1);
  now = .1;
  tick();
  assert(opened == 4 && live == 4);
  assert(checks.count == 8);
}
int main(void) {
  assert(url_hash("p2p://ABcd/2?tr=a") == url_hash("p2p://abcd/2?tr=b"));
  assert(url_hash("p2p://abcd/1") != url_hash("p2p://abcd/2"));
  assert(url_hash("https://example.invalid/ABC") != url_hash("https://example.invalid/abc"));
  begin();
  outcome[1] = MP_BAD_AUDIO;
  outcome[2] = outcome[3] = MP_UNAVAILABLE;
  outcome[5] = MP_CASTILIAN;
  now = .3;
  tick();
  assert(opened == 7 && live == 4 && !calls);
  now = .5;
  tick();
  outcome[4] = MP_CASTILIAN;
  now = 1;
  tick();
  now = 3;
  tick();
  assert(calls == 1 && kept == 4 && maximum == 4 && live == 0);

  begin();
  for (int i = 1; i < 8; ++i)
    outcome[i] = MP_UNAVAILABLE;
  outcome[8] = MP_MATCH;
  now = .4;
  tick();
  now = .8;
  tick();
  assert(calls == 1 && kept == 8 && opened == 8 && !live);
  // A fast 720p response must not close the race while 1080p is still viable.
  begin();
  outcome[1] = outcome[2] = outcome[3] = MP_UNAVAILABLE;
  outcome[5] = MP_CASTILIAN;
  now = .3;
  tick();
  now = .5;
  tick();
  now = 3;
  tick();
  assert(!calls);
  outcome[4] = MP_CASTILIAN;
  now = 6;
  tick();
  assert(calls == 1 && kept == 4 && !live);
  // A slow HD candidate that never responds does not cost us the fallback.
  begin();
  outcome[1] = outcome[2] = outcome[3] = MP_UNAVAILABLE;
  outcome[5] = MP_CASTILIAN;
  now = .3;
  tick();
  now = .5;
  tick();
  now = 11;
  tick();
  assert(calls == 1 && kept == 5 && !live);
  begin();
  best_choose_cancel(F.tok);
  assert(!calls && !live && !kept && !checks.items);
  begin();
  now = 11;
  tick();
  now = 22;
  tick();
  assert(nothing == 1 && !calls && !live);
  puts("Parallel source checks passed: preferred fourth, eighth, cancellation, timeout");
}
