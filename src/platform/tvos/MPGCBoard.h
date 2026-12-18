#pragma once
#include "core/collections.h"
#include "core/stremio.h"

// Data for the shared board. Tiles never enter the metadata or playback queues.
enum { MP_DOCK = 1, MP_FILTER, MP_CHANNEL, MP_FEATURE };
void mpgc_feature_move(int direction);
typedef void (*MPRowSink)(void *board, const char *title, int role, int section, int count);
void mpgc_rows(void *board, int live, MPRowSink add);
void mpgc_fill(int live, int section, int index, Item *item, ColFolder *tile);
void mpgc_choose(int live, int section, int index);
void mpgc_draw(int live, int section, int index, int focused, float x, float y, float w, float h);
void mpgc_live_enter(void);
int mpgc_addon_channels(void);
const ColFolder *mpgc_provider(void);

void mpgc_search_from(int tab);
int mpgc_in_provider(void);
void mpgc_header(void);
void mpgc_header_focus(int index, int unused);
int mpgc_header_key(int key);
void mpgc_profiles(void);

int board_live_hold(void);
int mpgc_hold_tile(int section, int index);
void mpgc_release_tile(int menu);
