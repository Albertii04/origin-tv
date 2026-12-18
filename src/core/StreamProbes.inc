#if SB_REMOTE_PAD
#include "platform/tvos/Probe.h"
static Resolve probes[MP_PROBES];

int mp_probe_open(int slot, const char *url) {
  Resolve *r = &probes[slot];
  memset(r, 0, sizeof *r);
  if (!parse_magnet(r, url) || ensure_engine())
    return 0;
  idleSince = 0;
  r->on = 1;
  return 1;
}
void mp_probe_close(int slot, int keep) {
  Resolve *r = &probes[slot];
  mp_sample_cancel(slot);
  if (r->on && r->stage && !keep && E && ENG() == ENG_ON)
    E->remove(r->ih);
  r->on = 0;
  idleSince = now_s();
}
int mp_probe_poll(int slot, const char *primary, const char *fallback) {
  Resolve *r = &probes[slot];
  if (!r->on || ENG() == ENG_FAILED)
    return MP_UNAVAILABLE;
  if (ENG() == ENG_OFF && ensure_engine())
    return MP_UNAVAILABLE;
  if (ENG() != ENG_ON || relocating)
    return MP_WAIT;
  if (!r->stage) {
    if (E->open(r->magnet, r->ih))
      return MP_UNAVAILABLE;
    r->stage = 1;
  }
  if (r->stage == 1) {
    static sbe_file files[512];
    int n = E->files(r->ih, files, 512);
    if (n == -1)
      return MP_WAIT;
    if (n <= 0)
      return MP_UNAVAILABLE;
    int idx = pick_file(files, n > 512 ? 512 : n, r->want);
    if (idx < 0 || !is_video(files[idx].path))
      return MP_UNAVAILABLE;
    r->idx = (unsigned)idx;
    r->stage = 2;
  }
  if (r->stage == 2) {
    char local[600];
    int ready = E->stream(r->ih, r->idx, local, sizeof local);
    if (ready <= 0)
      return ready < 0 ? MP_UNAVAILABLE : MP_WAIT;
    mp_sample_start(slot, local, primary, fallback);
    r->stage = 3;
  }
  return mp_sample_result(slot);
}
#endif
