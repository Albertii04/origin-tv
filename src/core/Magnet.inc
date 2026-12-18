/* the large public trackers that are still alive, on top of the addon's own */
static const char *PUBLIC_TRACKERS[] = { "udp://tracker.opentrackr.org:1337/announce",
                                         "udp://open.demonii.com:1337/announce",
                                         "udp://open.stealth.si:80/announce",
                                         "udp://tracker.torrent.eu.org:451/announce",
                                         "udp://exodus.desync.com:6969/announce",
                                         "udp://explodie.org:6969/announce",
                                         "udp://tracker.dler.org:6969/announce",
                                         "udp://opentracker.io:6969/announce",
                                         "udp://tracker.tiny-vps.com:6969/announce",
                                         "udp://tracker.theoks.net:6969/announce",
                                         "https://tracker.tamersunion.org:443/announce",
                                         "udp://tracker1.bt.moack.co.kr:80/announce" };

/* The active player and the bounded tvOS checks share the same magnet parser. */
typedef struct {
  int on;
  char ih[41], magnet[4096];
  int want;
  uint32_t idx;
  uint64_t size;
  double t0;
  P2pCb cb;
  void *ud;
  char status[256];
  int stage;
} Resolve;
static int hexval(int c) {
  return isdigit(c) ? c - '0' : tolower(c) - 'a' + 10;
}
static int parse_magnet(Resolve *request, const char *url) {
  if (strncmp(url, "p2p://", 6))
    return 0;
  /* p2p://<ih>/<idx>?tr=<encoded>&tr=... */
  const char *p = url + 6;
  int n = 0;
  while (n < 40 && isxdigit((unsigned char)p[n])) {
    request->ih[n] = (char)tolower((unsigned char)p[n]);
    n++;
  }
  request->ih[n] = 0;
  if (n != 40) {
    return 0;
  }
  p += 40;
  request->want = -1;
  if (*p == '/') {
    p++;
    if (isdigit((unsigned char)*p)) {
      long long w = strtoll(p, NULL, 10);
      request->want = w > INT_MAX ? INT_MAX : (int)w; /* (a number past an int's range: no file, never another one) */
    }
  }
  int m = snprintf(request->magnet, sizeof request->magnet, "magnet:?xt=urn:btih:%s", request->ih);
  const char *q = strchr(url, '?');
  while (q && (q = strstr(q, "tr=")) &&
         m < (int)sizeof request->magnet - 600) { /* the addon's own trackers first (already encoded) */
    q += 3;
    const char *e = strchr(q, '&');
    int l = e ? (int)(e - q) : (int)strlen(q);
    char dec[512];
    int k = 0;
    for (int i = 0; i < l && k < 511; i++) {
      if (q[i] == '%' && i + 2 < l) {
        dec[k++] = (char)(hexval(q[i + 1]) * 16 + hexval(q[i + 2]));
        i += 2;
      } else
        dec[k++] = q[i];
    }
    dec[k] = 0;
    if (!strncmp(dec, "udp://", 6) || !strncmp(dec, "http://", 7) || !strncmp(dec, "https://", 8) ||
        !strncmp(dec, "ws", 2))
      m += snprintf(request->magnet + m, sizeof request->magnet - m, "&tr=%.*s", l, q);
    q = e;
  }
  for (unsigned i = 0; i < sizeof PUBLIC_TRACKERS / sizeof *PUBLIC_TRACKERS && m < (int)sizeof request->magnet - 200;
       i++) { /* then the public ones, encoded */
    m += snprintf(request->magnet + m, sizeof request->magnet - m, "&tr=");
    for (const char *s = PUBLIC_TRACKERS[i]; *s && m < (int)sizeof request->magnet - 4; s++) {
      if (isalnum((unsigned char)*s) || *s == '.' || *s == '-' || *s == '_')
        request->magnet[m++] = *s;
      else
        m += snprintf(request->magnet + m, sizeof request->magnet - m, "%%%02X", (unsigned char)*s);
    }
    request->magnet[m] = 0;
  }
  return 1;
}
static int is_video(const char *n) {
  const char *d = strrchr(n, '.');
  if (!d)
    return 0;
  static const char *ext[] = { ".mp4", ".mkv", ".avi", ".ts", ".m4v", ".webm", ".mov" };
  for (unsigned i = 0; i < sizeof ext / sizeof *ext; i++)
    if (!strcasecmp(d, ext[i]))
      return 1;
  return 0;
}
/* the requested file when it is a video, else the largest video, else the largest file */
static int pick_file(const sbe_file *f, int n, int want) {
  if (want >= 0 && want < n && is_video(f[want].path))
    return want;
  if (want >= 0) {
    int nv = 0;
    for (int i = 0; i < n; i++)
      nv += is_video(f[i].path);
    if (nv > 1)
      return -1;
  } /* a pack without the file asked for: never another episode in its place */
  int best = -1;
  uint64_t mx = 0;
  for (int i = 0; i < n; i++)
    if (is_video(f[i].path) && f[i].size > mx) {
      mx = f[i].size;
      best = i;
    }
  if (best >= 0)
    return best;
  best = 0;
  mx = 0;
  for (int i = 0; i < n; i++)
    if (f[i].size > mx) {
      mx = f[i].size;
      best = i;
    }
  return best;
}
