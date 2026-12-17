/* tvOS: the Siri Remote's touch surface. SDL's view reads a swipe two ways at once: as arrow keys (four swipe
   recognizers, one key at the end of a swipe) and as touches (SDL_FINGER* events). The app steps the focus from the
   touches itself (core/swipe.c, main.c), so the recognizers go, or each swipe would move twice. Called on the main
   thread after the window exists. */
#import <UIKit/UIKit.h>
#include <SDL2/SDL.h>
#include <SDL2/SDL_syswm.h>
#include "platform/tvos/remote.h"
#include "platform/plat.h"
#include "core/swipe.h"
#include "core/store.h"
#include <string.h>
#include <math.h>
#include "core/app.h"
#include "core/keys.h"
#include "screens/player.h"

static __weak UIViewController *host;
static __weak UIAlertController *picker;
static CGVector hintVector;
static unsigned hintAt, lastFrame;
static int reduce, pressing;
static float mx, my, vx, vy, pressure, vp, hopX, hopY;
static unsigned pressAt;
void OriginTVHint(CGVector direction) {
  static int reported;
  if (!reported && hypot(direction.dx,direction.dy)>.02) {
    fprintf(stderr,"[tv-motion] UIKit movement hint received\n"); reported=1;
  }
  hintVector = direction;
  hintAt = SDL_GetTicks();
}
int tv_reduce_motion(void) { return reduce; }
void tv_motion(float *x, float *y, float *press) {
  *x = reduce ? 0 : mx;
  *y = reduce ? 0 : my;
  *press = reduce ? 0 : pressure;
}
static float unit(float x) { return fminf(1, fmaxf(-1, x)); }
/* Closed form of a damped spring, independent of the display refresh rate. */
static void relax(float *x, float *v, float goal, float dt, float omega) {
  float d=*x-goal, e=expf(-omega*dt), q=(*v + omega*d)*dt;
  *x=goal+(d+q)*e;
  *v=(*v-omega*q)*e;
  if (fabsf(*x-goal)<.0005f && fabsf(*v)<.02f) { *v=0; *x=goal; }
}
int tv_touch_picker(const char *title, const char *desc, const char **labels, int selected,
                    const char *cancel, void (*action)(int)) {
  extern UIViewController *mp_presenter(void);
  UIViewController *presenter = mp_presenter() ?: host;
  if (!presenter.view.window || presenter.presentedViewController || !NSThread.isMainThread) return 0;
  UIAlertController *a=[UIAlertController alertControllerWithTitle:@(title) message:@(desc)
                           preferredStyle:UIAlertControllerStyleActionSheet];
  for (int i=0; i<3; ++i) {
    NSString *name = @(labels[i]);
    if (i==selected) name = [@"✓  " stringByAppendingString:name];
    UIAlertAction *item=[UIAlertAction actionWithTitle:name style:UIAlertActionStyleDefault
                   handler:^(UIAlertAction *sender) { remote_pad_reset(); action(i); }];
    [a addAction:item];
  }
  [a addAction:[UIAlertAction actionWithTitle:@(cancel) style:UIAlertActionStyleCancel
                 handler:^(UIAlertAction *sender) { remote_pad_reset(); }]];
  remote_pad_reset();
  picker=a;
  [presenter presentViewController:a animated:!reduce completion:nil];
  return 1;
}

static void drop_swipes(UIView *v) {
  for (UIGestureRecognizer *g in [v.gestureRecognizers copy])
    if ([g isKindOfClass:UISwipeGestureRecognizer.class])
      [v removeGestureRecognizer:g];
  for (UIView *s in v.subviews)
    drop_swipes(s);
}

void tvos_remote_prepare(SDL_Window *w) {
  SDL_SysWMinfo i;
  SDL_VERSION(&i.version);
  if (!w || !SDL_GetWindowWMInfo(w, &i) || i.subsystem != SDL_SYSWM_UIKIT)
    return;
  UIWindow *win = i.info.uikit.window;
  extern void mpgc_bind(UIWindow *);
  mpgc_bind(win);
  if (win.rootViewController.view)
    drop_swipes(win.rootViewController.view);
  drop_swipes(win);
  host = win.rootViewController;
  [host setNeedsFocusUpdate];
  [host updateFocusIfNeeded];
  fprintf(stderr,"[tv-motion] UIKit focus surface %s\n",host.view.canBecomeFocused ? "ready" : "fallback");
}

static Swipe pad; /* the Siri Remote's touch surface */
static SDL_FingerID padFinger;

void remote_pad_reset(void) {
  swipe_reset(&pad);
  pressing=pressAt=lastFrame=hintAt=0;
  mx=my=vx=vy=pressure=vp=hopX=hopY=0;
}
int remote_pad_event(const SDL_Event *e) {
  if (e->type == SDL_KEYUP && plat_map_key(&e->key) == K_OK) pressing=0;
  if (e->type == SDL_KEYDOWN) {
    int k = plat_map_key(&e->key);
    if (k==K_OK && !e->key.repeat) { pressing=1; pressAt=SDL_GetTicks(); }
    if (!e->key.repeat && k>=K_LEFT && k<=K_DOWN) {
      hopX = k==K_LEFT ? .48f : k==K_RIGHT ? -.48f : 0;
      hopY = k==K_UP ? .48f : k==K_DOWN ? -.48f : 0;
    }
    if ((k >= K_LEFT && k <= K_DOWN) || k == K_OK)
      swipe_cancel(&pad); /* a click on the surface (its edge is an arrow, its middle Select): not a swipe too */
    return 0;
  }
  if (e->type == SDL_FINGERDOWN) {
    if (pad.down && !pad.dead && e->tfinger.fingerId != padFinger && e->tfinger.timestamp-pad.lt < 650)
      return 1;
    app_touch();
    padFinger = e->tfinger.fingerId;
    const char *pref = store_get("tvRemoteTouchV2", "gentle");
    SwipeMode mode = !strcmp(pref, "classic") ? SW_CLASSIC :
                     !strcmp(pref, "gentle") ? SW_GENTLE : SW_SINGLE;
    swipe_begin(&pad, e->tfinger.x, e->tfinger.y, e->tfinger.timestamp, mode);
    return 1;
  }
  if (e->type == SDL_FINGERMOTION || e->type == SDL_FINGERUP) {
    if (e->tfinger.fingerId == padFinger) { /* (one finger: a second is not a swipe) */
      if (e->type == SDL_FINGERMOTION)
        swipe_move(&pad, e->tfinger.x, e->tfinger.y, e->tfinger.timestamp);
      else
        swipe_up(&pad, e->tfinger.x, e->tfinger.y, e->tfinger.timestamp);
    }
    return 1;
  }
  /* (the surface is no mouse: a touch that SDL made a click of would press what the finger's place maps to) */
  return (e->type == SDL_MOUSEMOTION && e->motion.which == SDL_TOUCH_MOUSEID) ||
         ((e->type == SDL_MOUSEBUTTONDOWN || e->type == SDL_MOUSEBUTTONUP) && e->button.which == SDL_TOUCH_MOUSEID);
}
void remote_pad_tick(void) {
  unsigned now = SDL_GetTicks();
  float dt = lastFrame ? fminf(.05f, (now-lastFrame)*.001f) : 1.f/60;
  lastFrame = now;
  reduce = UIAccessibilityIsReduceMotionEnabled() || !strcmp(store_get("reduceMotion","false"),"true");
  if (picker.presentingViewController) return;
  if (pressing && now-pressAt>1600) pressing=0;
  int live = pad.down && !pad.dead && !player_open();
  float x=0,y=0;
  if (live) {
    x=unit((pad.lx-pad.x0)*7.5f);
    y=unit((pad.ly-pad.y0)*7.5f);
    if (hintAt && now-hintAt < 84 && !pad.steps && hypot(hintVector.dx,hintVector.dy) > .015) {
      x=.45f*x+.55f*unit(hintVector.dx);
      y=.45f*y+.55f*unit(hintVector.dy);
    }
    if (pad.mode == SW_CLASSIC && pad.steps) x=y=0;
  }
  relax(&mx,&vx,unit(x+hopX),dt,live ? 48 : 25);
  relax(&my,&vy,unit(y+hopY),dt,live ? 48 : 25);
  relax(&pressure,&vp,pressing || (pressAt && now-pressAt < 95) ? 1 : 0,dt,38);
  hopX*=expf(-13*dt); hopY*=expf(-13*dt);
  int dx, dy;
  if (!swipe_take(&pad, SDL_GetTicks(), &dx, &dy)) /* (one step a frame, spaced by the swipe) */
    return;
  hopX=-dx*.56f;
  hopY=-dy*.56f;
  if (player_open())
    swipe_cancel(&pad); /* the player: one press per swipe (seek_by speeds up presses that come fast) */
  int k = dx < 0 ? K_LEFT : dx > 0 ? K_RIGHT : dy < 0 ? K_UP : K_DOWN;
  app_key(k, 1, 0); /* a step of the focus, as the arrow's own press and release */
  app_key(k, 0, 0);
}
