#include "core/anim.h"
#include <stdio.h>
#include <assert.h>
unsigned anim_moves;
int main(void) {
  for (int fps=24;fps<=120;fps+=6) {
    Tween t={0};float prev=0;
    for (int i=0;i<fps*2;i++) {
      if (!i) tween_to(&t, 1, .38, EASE_TV);
      if (i==fps/6) {
        float speed=t.velocity;assert(speed>0);
        tween_to(&t, 2, .38, EASE_TV);
        assert(t.velocity==speed);
      }
      if (i==fps) tween_to(&t,0,.4,EASE_TV);
      tween_tick(&t,1.f/fps);
      assert(t.v>=0 && t.v<=2 && isfinite(t.v));
      assert(i<fps ? t.v>=prev : t.v<=prev);
      prev=t.v;
    }
    assert(t.v==0 && !t.on);
  }
  puts("Motion timing tests passed, including rapid retarget, stop and reversal.");
}
