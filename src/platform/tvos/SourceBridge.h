#pragma once
#include <stdint.h>

// Main-thread ABI. The Swift side takes copies of the input strings immediately.
// A non-NULL callback is always deferred and called once, even for an empty answer.
typedef void (*MPSourceAnswer)(const char *json, void *ud);
int mp_sources_supported(const char *type, const char *video);
void mp_sources_load(uint64_t account, int profile, int mask, const char *type, const char *video,
                     const char *name, const char *localized, const char *year, int tmdb, int provider,
                     MPSourceAnswer answer, void *ud);
void mp_sources_leave(void);
void mp_sources_hint(char *text, int capacity);
