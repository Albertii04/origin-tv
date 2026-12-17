#include "core/swipe.h"
#include <assert.h>
#include <stdio.h>
#include <math.h>

static int stroke(SwipeMode mode, float x, float y, unsigned duration, int samples, int delay, int expectedX, int expectedY) {
  Swipe s = {0};
  int steps = 0, dx, dy;
  unsigned base = 1000;
  float x0 = x < 0 ? 1 : 0, y0 = y < 0 ? 1 : 0;
  swipe_begin(&s, x0, y0, base, mode);
  for (int i = 1; i <= samples; i++) {
    unsigned ms = base + duration*i/samples;
    float f = (float)i / samples;
    if (i == samples) swipe_up(&s, x0+x, y0+y, ms);
    else swipe_move(&s, x0+x*f, y0+y*f, ms);
    if ((!delay || i == samples) && swipe_take(&s,ms,&dx,&dy)) {
      assert(dx == expectedX && dy == expectedY);
      steps++;
    }
  }
  for (int i = 1; i < 80; ++i)
    assert(!swipe_take(&s,base+duration+16*i,&dx,&dy));
  return steps;
}
int main(void) {
  int trials=0;
  for (int d=-1; d<=1; d+=2)
    for (int axis=0;axis<2;axis++)
      for (int a=1; a<=10; ++a)
        for (int t=0;t<=1000;t+=25)
          for (int n=1;n<=64;n*=2)
            for (int delay=0;delay<=1;delay++) {
              float f=d*a*.1f;
              int r=stroke(SW_SINGLE,axis?.025f:f,axis?f:.025f,t,n,delay,axis?0:d,axis?d:0);
              assert(r==(a>=2));
              int g=stroke(SW_GENTLE,axis?.025f:f,axis?f:.025f,t,n,delay,axis?0:d,axis?d:0);
              assert(g<=(axis?3:4));
              assert(t>=140 || g<=1);
              trials+=2;
            }
  assert(stroke(SW_SINGLE,.125f,.01f,72,5,0,1,0)==1);
  assert(stroke(SW_SINGLE,.08f,.095f,45,5,0,0,0)==0);
  assert(stroke(SW_SINGLE,.14f,.155f,95,5,0,0,0)==0);
  assert(stroke(SW_GENTLE,1,0,1100,60,0,1,0)==4);
  assert(stroke(SW_GENTLE,0,-1,1100,60,0,0,-1)==3);
  Swipe s={0}; int x,y;
  swipe_begin(&s,.2f,.2f,100,SW_SINGLE);
  swipe_move(&s,.5f,.2f,117);
  swipe_cancel(&s);
  swipe_up(&s,.9f,.2f,154);
  assert(!swipe_take(&s,180,&x,&y));
  for (int i=0;i<2;++i) {
    swipe_begin(&s,.5f,.5f,210+i*43,SW_SINGLE);
    swipe_move(&s,.32f,.5f,222+i*43);
    assert(swipe_take(&s,222+i*43,&x,&y) && x==-1 && !y);
    swipe_up(&s,.95f,.6f,242+i*43);
    assert(!swipe_take(&s,243+i*43,&x,&y));
  }
  printf("%d gesture simulations and targeted click, reversal and timing tests passed\n",trials);
}
