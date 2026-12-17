#pragma once
#include <ctype.h>
#include <string.h>
#include <strings.h>

// A language tag alone cannot distinguish the Spanish variants.
static inline int mp_voice(const char *language, const char *description) {
  if (!strcasecmp(language, "es-ES") || !strcasecmp(language, "es_ES"))
    return 2;
  if (strcasestr(description, "castellano") || strcasestr(description, "es-ES") ||
      strcasestr(description, "españa") || strstr(description, "🇪🇸"))
    return 2;
  if (!strcasecmp(language, "es-419") || !strcasecmp(language, "es-MX") ||
      strcasestr(description, "latino") || strcasestr(description, "latam") ||
      strcasestr(description, "latin american") || strstr(description, "🇲🇽"))
    return 0;
  return 1;
}

// A tracker list is not a new source. Keep file indices distinct for packs.
static inline size_t mp_identity_length(const char *url) {
  return !strncmp(url, "p2p://", 6) ? strcspn(url, "?") : strlen(url);
}

static inline int mp_start_expired(int automatic, int resolving, int started, int pictured, double seconds) {
  return automatic && !pictured && (resolving ? seconds >= 14 : started && seconds >= 24);
}

static inline int mp_directory(const char *name) {
  return !strncasecmp(name, "WatchHub", 8) || !strncasecmp(name, "TMDB Streaming", 14);
}
