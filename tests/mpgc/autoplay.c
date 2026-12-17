#include "core/best.h"
#include "platform/tvos/AutoPlay.h"
#include <assert.h>
#include <stdio.h>

const char *T(const char *text) { return text; }
const char *T1(const char *text, const char *key, const char *value) { return text; }
const TvCaps *best_caps(void) { return NULL; }
double best_net_mbps(void) { return 0; }

int main(void) {
  TvCaps caps = {2160, 0, 0, 0, 1, 1, 0, 0};
  Stream movies[] = {
    {.url = "a", .name = "2160p English WEB-DL"},
    {.url = "b", .name = "2160p Español Latino WEB-DL"},
    {.url = "c", .name = "1080p Castellano WEB-DL 👤 915", .p2p = 1},
    {.url = "d", .name = "720p Castellano WEB-DL"},
    {.url = "e", .name = "2160p Castellano WEB-DL"},
    {.url = "f", .name = "2160p Castellano CAM"}
  };
  const Stream *options[6];
  for (int i = 0; i < 6; i++)
    options[i] = &movies[i];
  BestOrder order;
  best_order_for("lang", "", &order);
  BestLangs langs = {"spa", "", ""};
  BestRate r;
  assert(best_pick_o(options, 4, 120, &caps, 500, &r, &langs, &order) == &movies[2]);
  assert(best_pick_o(options, 6, 120, &caps, 500, &r, &langs, &order) == &movies[4]);
  caps.maxRes = 1080;
  assert(best_pick_o(options, 6, 120, &caps, 500, &r, &langs, &order) == &movies[2]);
  caps.maxRes = 2160;
  strcpy(langs.pri, "eng");
  assert(best_pick_o(options, 6, 120, &caps, 500, &r, &langs, &order) == &movies[0]);
  assert(mp_start_expired(1, 1, 0, 0, 14));
  assert(!mp_start_expired(0, 1, 0, 0, 50));
  assert(!mp_start_expired(1, 0, 1, 1, 50));
  assert(mp_start_expired(1, 0, 1, 0, 24));
  assert(!mp_start_expired(1, 0, 1, 0, 23));
  assert(mp_directory("TMDB Streaming ES") && mp_directory("WatchHub") && !mp_directory("My TV"));
  assert(mp_identity_length("p2p://file/4?tr=a") == strlen("p2p://file/4"));
  assert(mp_identity_length("https://example.org/a?id=x") == strlen("https://example.org/a?id=x"));
  assert(mp_voice("es-ES", "") > mp_voice("es-419", ""));
  puts("MPGC automatic selection, display limits, language and timeout checks passed");
}
