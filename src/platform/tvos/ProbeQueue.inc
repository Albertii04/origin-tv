// Included by best.c on tvOS. Candidates point into F.all, frozen while F.fin is set.
// Only the winning handle survives. p2p_resolve opens that same engine ID idempotently.
#include "platform/tvos/Probe.h"
static struct {
  BestRate *items;
  int count, next;
  double firstReady, lastPoll;
  struct {
    const BestRate *candidate;
    double opened;
    int state;
  } lane[MP_PROBES];
} checks;

static void checks_end(int keep) {
  for (int i = 0; i < MP_PROBES; ++i)
    if (checks.lane[i].candidate)
      mp_probe_close(i, i == keep);
  free(checks.items);
  memset(&checks, 0, sizeof checks);
}

static int check_order(const void *a, const void *b) {
  const BestRate *x = a, *y = b;
  if (better_by(x, y, &F.ord)) return -1;
  if (better_by(y, x, &F.ord)) return 1;
  return (x->s > y->s) - (x->s < y->s);
}

// A Stremio addon and a native channel can return the same file with different trackers.
// The ranking is already final here. Keep the highest ranked copy even across later probe batches.
static void checks_unique(void) {
  size_t capacity = (size_t)checks.count * 2 + 1;
  const char **seen = calloc(capacity, sizeof *seen);
  if (!seen)
    return;
  int out = 0;
  for (int i = 0; i < checks.count; i++) {
    const char *url = checks.items[i].s->url;
    if (!strncmp(url, "p2p://", 6)) {
      size_t n = mp_identity_length(url);
      size_t pos = url_hash(url) % capacity;
      while (seen[pos] && (mp_identity_length(seen[pos]) != n || strncasecmp(url, seen[pos], n)))
        pos = (pos + 1) % capacity;
      if (seen[pos])
        continue;
      seen[pos] = url;
    }
    if (out != i)
      checks.items[out] = checks.items[i];
    ++out;
  }
  checks.count = out;
  free(seen);
}

static int checks_start(void) {
  if (!F.n || F.first || F.prefer || !F.ord.n || F.ord.c[0] != BEST_C_LANG)
    return 0;
  checks.items = calloc((size_t)F.n, sizeof *checks.items);
  if (!checks.items)
    return 0;
  const BestOrder *prev = curOrd;
  const BestLangs *langs = curLangs;
  curLangs = &F.langs;
  curOrd = &F.ord;
  for (int i = 0; i < F.n; ++i) {
    const Stream *s = &F.all[i];
    BestRate item = {0};
    if (s->url[0] && first_usable_and_fresh(s) && rate(s, &F.rankCaps, F.rankMbps, F.dur, &item, NULL)) {
      item.place = F.place[i];
      checks.items[checks.count++] = item;
    }
  }
  curOrd = prev;
  curLangs = langs;
  qsort(checks.items, (size_t)checks.count, sizeof *checks.items, check_order);
  checks_unique();
  if (!checks.count || strncmp(checks.items[0].s->url, "p2p://", 6)) {
    checks_end(-1);
    return 0;
  }
  F.fin = 1;
  return 1;
}

static int checks_duplicate(const char *url) {
  for (int j = 0; j < MP_PROBES; ++j) {
    const BestRate *other = checks.lane[j].candidate;
    if (other && !strncasecmp(other->s->url, url, 46))
      return 1; // One engine handle per infohash. Do not remove another lane's file.
  }
  return 0;
}

static void checks_finish(int keep, const BestRate *winner) {
  BestDoneCb cb = F.cb;
  void *ud = F.ud;
  BestRate rateCopy;
  Stream stream;
  if (winner) {
    stream = *winner->s;
    rateCopy = *winner;
    rateCopy.s = &stream;
  }
  fprintf(stderr, "[best] checked %d candidates, selected %s\n", checks.next,
          winner ? (keep >= 0 ? "local stream" : "direct") : "none");
  checks_end(keep);
  flow_end();
  if (cb)
    cb(winner ? &stream : NULL, winner ? &rateCopy : NULL, ud);
}

static int checks_better(int i, int best) {
  const BestRate *a = checks.lane[i].candidate, *b = checks.lane[best].candidate;
  int x = checks.lane[i].state, y = checks.lane[best].state;
  if (!strcmp(F.langs.pri, "spa") && x >= MP_MATCH && y >= MP_MATCH) {
    // When the tracks settle the language, don't let an addon's weaker tag
    // demote a higher resolution of the same dub.
    BestRate left = *a, right = *b;
    left.voice = right.voice = 4;
    left.tier = right.tier = 0;
    if (better_by(&left,&right,&F.ord)) return 1;
    if (better_by(&right,&left,&F.ord)) return 0;
  }
  return x != y ? x > y : a < b;
}

static void checks_tick(double now) {
  if (!checks.items || now - checks.lastPoll < .065)
    return;
  checks.lastPoll = now;
  int active = 0, best = -1, waiting = 0;
  const BestRate *direct = NULL;
  for (int i = 0; i < MP_PROBES; ++i) {
    const BestRate *c = checks.lane[i].candidate;
    if (c && !checks.lane[i].state) {
      int result = mp_probe_poll(i, F.langs.pri, F.langs.fb);
      if (result == MP_WAIT && now - checks.lane[i].opened >= 10)
        result = MP_UNAVAILABLE;
      // Generic spa metadata alone cannot identify the dub. A named edition
      // is usable unless the audio header contradicts it.
      int uncertain = result > 0 && result != MP_CASTILIAN &&
                      !strcmp(F.langs.pri, "spa") && c->voice != 4;
      if (result < 0 || uncertain) {
        if (result == MP_BAD_AUDIO)
          best_wrong_audio(c->s, F.vid, F.langs.pri);
        else if (!uncertain)
          best_skip(c->s->url);
        mp_probe_close(i, 0);
        checks.lane[i].candidate = NULL;
        c = NULL;
      } else {
        checks.lane[i].state = result;
      }
    }
    while (!c && checks.next < checks.count) {
      const BestRate *next = &checks.items[checks.next];
      if (strncmp(next->s->url, "p2p://", 6)) {
        direct = next;
        break;
      }
      checks.next++;
      if (checks_duplicate(next->s->url) || !first_usable_and_fresh(next->s) ||
          !mp_probe_open(i, next->s->url))
        continue;
      checks.lane[i].candidate = c = next;
      checks.lane[i].opened = now;
      checks.lane[i].state = MP_WAIT;
    }
    if (!c)
      continue;
    ++active;
    int score = checks.lane[i].state;
    if (!score)
      ++waiting;
    else if (best < 0 || checks_better(i, best))
      best = i;
  }
  if (!active) {
    checks_finish(-1, direct);
    return;
  }
  if (best < 0)
    return;
  if (!checks.firstReady)
    checks.firstReady = now;
  // Keep the playable fallback open until better candidates finish their own
  // bounded probes. Only lower-priority alternatives get a short grace period.
  if (waiting && now - F.t0 < MP_CHECK_SECONDS - 5) {
    const BestRate *ready = checks.lane[best].candidate;
    for (int i = 0; i < MP_PROBES; ++i) {
      const BestRate *pending = checks.lane[i].candidate;
      if (!pending || checks.lane[i].state)
        continue;
      if (pending < ready || pending->res > ready->res || now - checks.firstReady < 2.0)
        return;
    }
  }
  checks_finish(best, checks.lane[best].candidate);
}
