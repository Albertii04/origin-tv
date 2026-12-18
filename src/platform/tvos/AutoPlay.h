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
      !strcasecmp(language, "es_419") || !strcasecmp(language, "es_MX") ||
      !strcasecmp(language, "spl") || strcasestr(description, "es-419") ||
      strcasestr(description, "es-MX") || strcasestr(description, "latinoamérica") ||
      strcasestr(description, "latino") || strcasestr(description, "latam") ||
      strcasestr(description, "latin american") || strstr(description, "🇲🇽"))
    return 0;
  return 1;
}

// A flag can describe subtitles. Prefer a named audio release to an unqualified flag.
static inline int mp_spanish_evidence(const char *text) {
  if (strcasestr(text, "castellano") || strcasestr(text, "es-ES") || strcasestr(text, "españa"))
    return 4;
  if (mp_voice("", text) == 0)
    return 0;
  if (strcasestr(text, "spanish") || strcasestr(text, "español") || strcasestr(text, "espanol"))
    return 3;
  const char *f = text;
  int flags = 0;
  while ((f = strstr(f, "\xf0\x9f\x87")) != NULL) {
    ++flags;
    f += 3;
  }
  return flags > 8 ? 1 : 2;
}

#define MP_CHECK_SECONDS 45
static inline int mp_retry_allowed(double left) {
  return left >= 4;
}

// A tracker list is not a new source. Keep file indices distinct for packs.
static inline size_t mp_identity_length(const char *url) {
  return !strncmp(url, "p2p://", 6) ? strcspn(url, "?") : strlen(url);
}

static inline int mp_start_expired(int automatic, int resolving, int started, int pictured, double seconds) {
  return automatic && !pictured && (resolving ? seconds >= 10 : started && seconds >= 18);
}

static inline int mp_directory(const char *name) {
  return !strncasecmp(name, "WatchHub", 8) || !strncasecmp(name, "TMDB Streaming", 14);
}
