#pragma once

// The engine shares a connection budget. Never launch all of an addon's torrents.
#define MP_PROBES 4
enum { MP_BAD_AUDIO = -2, MP_UNAVAILABLE = -1, MP_WAIT = 0, MP_BYTES = 1, MP_MATCH = 2, MP_CASTILIAN = 3 };
int mp_probe_open(int slot, const char *url);
int mp_probe_poll(int slot, const char *primary, const char *fallback);
void mp_probe_close(int slot, int keep);
void mp_sample_start(int slot, const char *url, const char *primary, const char *fallback);
int mp_sample_result(int slot);
void mp_sample_cancel(int slot);
int mp_sample_tracks(const unsigned char *data, long count, const char *primary, const char *fallback);
