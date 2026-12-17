/* The Siri Remote's touch surface (remote_tvos.m): its swipes as steps of the focus. main.c has three hooks. */
#ifndef SB_REMOTE_H
#define SB_REMOTE_H
#if !SB_REMOTE_PAD
static inline int tv_reduce_motion(void) { return 0; }
static inline void tv_motion(float *x, float *y, float *p) { *x=*y=*p=0; }
#else
#include <SDL2/SDL.h>

/* 1: the event was the surface's (a touch, or a mouse event SDL made of one) and is taken; a click (an arrow, Select)
   only ends the swipe in progress, and is not taken */
int remote_pad_event(const SDL_Event *e);
/* once a frame: the next step of the swipe that is due goes to the app as an arrow's press */
void remote_pad_tick(void);
/* the app went away: a swipe in progress is dropped */
void remote_pad_reset(void);
void tv_motion(float *x, float *y, float *press);
int tv_reduce_motion(void);
int tv_touch_picker(const char *title, const char *desc, const char **labels, int selected, const char *cancel,
                    void (*action)(int));
#endif
#endif
