#pragma once
#include "ViewKinds.h"
#include <stdint.h>

// Main-thread contract between the portable screen models and the Apple TV view hierarchy.
void mp_scene_begin(void);
void mp_scene_end(void);
void mp_poster_begin(void);
void mp_poster_end(void);
int mp_scene_visible(void);
int mp_scene_owns_remote(void);
void mp_keyboard(int active);
void mpgc_tick(void);
void mp_shelf_tick(void);
void mp_shelf_link(const char *text);
void mp_scene_modal(void);
void mp_scene_stop(void);
void mp_pixels(unsigned handle, const unsigned char *pixels, int width, int height, int channels);
void mp_pixels_write(unsigned handle, const unsigned char *pixels, int x, int y, int w, int h, int channels);
void mp_pixels_drop(unsigned handle);
int mp_picture(unsigned handle, float x, float y, float w, float h, float radius, uint32_t color, float u, float v,
               float u1, float v1, float angle);
int mp_shape(float x, float y, float w, float h, float radius, uint32_t start, uint32_t end, int horizontal,
             float stroke, float blur);
int mp_text(const char *text, float x, float y, float width, float height, float px, int weight, uint32_t color,
            float tracking, int align);
void mp_cutout(float x, float y, float w, float h, float radius, float opacity);
typedef struct {
  const char *label, *symbol;
  float x, width;
  int current;
} MPTab;
int mp_tabs(float y, float height, const MPTab *tabs, int count, int focused);
// Native navigation has stable identities even when a tab is hidden.
void mp_navigate(int movement, float x, float y);
void mp_account(const char *name, unsigned color, unsigned texture, int guest);
void mp_destination(int id, const char *label, const char *symbol, float x, float width, int current, int focused,
                    int profile);
void tv_nav_target(int id, int activate);
void mp_binding(int selected, const char *label);
void mp_player_target(float x, float y, float w, float h, int kind, int index, int selected, const char *label);

int mp_ambient_store(int slot, unsigned texture);
int mp_ambient_draw(int slot, float x, float y, float w, float h, float opacity);
void mp_dock(float x, float y, float w, float h);
int mp_material(float x, float y, float w, float h, float radius);
int mp_progress(float x, float y, float w, float h, float fraction, uint32_t color);
int mp_symbol(const char *key, float x, float y, float size, uint32_t color);

// Native media controls. No model pointers survive a frame.
void mp_action(const char *symbol, int marked, float hold);
void mp_transport(float x, float y, float w, float h, int index, int selected, int enabled, const char *label,
                  const char *symbol);
void mp_prompt(float x, float y, float w, float h, int index, int selected, int enabled, const char *label,
               const char *symbol, float progress);
enum { MP_SOURCES = 1, MP_PLAYBACK, MP_SOURCE_INFO };
int mp_options(int mode, const char *title, const char *subtitle, int columns, int interactive, float opacity);
void mp_option(int column, const char *label, const char *detail, int active, int marked, int enabled);
void mp_option_art(int column, unsigned texture, uint32_t swatch);
void mp_option_text(const char *text, float offset);

typedef void (*MPSheetChoice)(int index);
int mp_sheet(int menu, const char *title, const char *body, const char *const *labels, int count, int initial,
             MPSheetChoice select);
int mp_settings(const char *title, int active, const char *hint, float preview_height);
void mp_setting_row(int id, const char *title, const char *detail, const char *value, const char *icon, int style);
void mp_settings_end(void);
void tv_preferences_input(int token);

void mp_probe_begin(int enabled);
int mp_probe_ready(void);
void mp_probe_finish(void);
void mp_title_audio(const char *type, const char *id);
int mp_av_load(const char *url, const char *title, double at, const char *language);
int mp_av_event(void);

int mp_timeline(float center, double duration, double position, double buffered, int focus, const char *elapsed,
                const char *remaining, const char *offset, const double *marks);
int mp_scrub_ready(void);
void mp_scrub(int phase, double translation);

int mp_detail_block(int kind, float x, float y, float width, float height, const char *const *fields, int count,
                    unsigned texture, double value);
