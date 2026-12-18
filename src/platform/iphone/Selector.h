#pragma once
int mp_selection_begin(int count, const char *video, const char *language, int minutes, double mbps);
void mp_selection_add(int index, const char *url, const char *name, const char *title,
                      const char *filename, double bytes, int cached);
int mp_selection_poll(void);
void mp_selection_cancel(void);
int mp_spanish_track(const char *language, const char *title);
