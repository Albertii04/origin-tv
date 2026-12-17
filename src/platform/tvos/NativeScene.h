#pragma once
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
void mp_binding(int selected, const char *label);
void mp_player_target(float x, float y, float w, float h, int kind, int index, int selected, const char *label);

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
