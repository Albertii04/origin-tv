#!/bin/bash
# Exercise the actual remote tab switch and deferred selection with an in-memory
# board. All Discover destinations update the same SCR_DISC route.
set -eu
cd "$(dirname "$0")/../.."
mkdir -p build
{
  cat <<'C'
#include <assert.h>
#include <stdio.h>
#define SB_REMOTE_PAD 1
C
  grep '^#define NAV_' src/core/app.h
  cat <<'C'
typedef enum { SCR_SEARCH, SCR_HOME, SCR_DISC, SCR_COL, SCR_LIB, SCR_SET, SCR_DETAIL, SCR_SIM, SCR_CAT } Scr;
static Scr SCR, backStack[8];
static int nback, board, rtl, bodyLive;
static struct { int kind, dx, x, y; } navf;
static struct { int idx, active, want, chipX[NAV_N], chipW[NAV_N]; } topNav;
enum { NAV_ZOOM, NAV_SLIDE, BAR_Y };
static int i18n_rtl(void) { return rtl; }
static void body_seen(void) {}
static void topnav_paint(void) {}
static void search_set_live_only(int value) {}
static int chipOn(int i) { return 1; }
static int app_is_board(Scr page) { return page == SCR_HOME || page == SCR_DISC || page == SCR_COL; }
static void app_go(Scr page, const void *params, int noStack) { SCR = page; }
static int board_disc_type(void) { return board; }
static int board_is_live(void) { return board == 5; }
static void board_disc_type_set(int value) { board = value; }
C
  sed -n '/^static void nav_slide(int dir) {/,/^}/p' src/core/app.c
  sed -n '/^static Scr tab_scr(void) {/,/^static int chipCur(int i) {/p' src/core/app.c | sed '$d'
  sed -n '/^void topnav_switch(int i) {/,/^static void topnav_enter_content(void) {/p' src/core/app.c | sed '$d'
  cat <<'C'
int main(void) {
  for (rtl = 0; rtl <= 1; rtl++)
    for (int first = NAV_HOME; first <= NAV_LIB; first++)
      for (int last = NAV_HOME; last <= NAV_LIB; last++) {
        if (first == last) continue;
        topNav.idx = -1;
        topnav_switch(first);
        assert(tab_of(tab_scr()) == first);
        navf.dx = 0;
        topNav.idx = topNav.want = last;
        topnav_flush(0);
        assert(tab_of(tab_scr()) == last);
        assert(navf.kind == NAV_SLIDE && navf.dx == (last > first ? 1 : -1) * (rtl ? -1 : 1));
        if (SCR == SCR_DISC) {
          backStack[0] = SCR;
          backStack[1] = SCR_DETAIL;
          nback = 2;
          SCR = SCR_SIM;
          assert(tab_of(tab_scr()) == last);
        }
      }
  puts("MPGC tab directions and detail return paths OK");
}
C
} | xcrun clang -Wall -Werror -x c -std=c11 -o build/mpgc-navigation -
build/mpgc-navigation

# Physical presses, held repeat bursts, touch momentum and reversals.
sed -n '/^struct MenuStepGate {/,/^}/p' src/platform/tvos/Navigation.swift > build/mpgc-menu.swift
cat >> build/mpgc-menu.swift <<'SWIFT'
var gate = MenuStepGate()
gate.begin(1)
assert(gate.accept(1, now: 0))
for i in 1...40 {
    gate.begin(1)
    assert(!gate.accept(1, now: Double(i) / 10))
}
gate.end()
gate.begin(1)
assert(gate.accept(1, now: 4.01))
gate.end()
assert(gate.accept(-1, now: 4.02))
assert(!gate.accept(-1, now: 4.27))
assert(!gate.accept(-1, now: 4.47))
assert(gate.accept(-1, now: 4.85))
SWIFT
xcrun swift build/mpgc-menu.swift

# Global menu uses a single focus target. Count physical gestures, not move events.
sed -n '/^struct MainMenuGate {/,/^}/p' src/platform/tvos/Navigation.swift > build/mpgc-global.swift
cat >> build/mpgc-global.swift <<'SWIFT'
var main = MainMenuGate()
assert(main.press(true, now: 0))
for i in 1...40 {
    let time = Double(i) / 10
    assert(!main.press(true, now: time))
    assert(!main.move(now: time))
}
_ = main.press(false, now: 4.01)
assert(!main.move(now: 4.02))
assert(main.press(true, now: 4.09))
_ = main.press(false, now: 4.12)
main.touch(true, now: 4.22)
assert(main.move(now: 4.24))
assert(!main.move(now: 5.3))
assert(!main.press(true, now: 5.4))
_ = main.press(false, now: 5.44)
main.touch(false, now: 5.48)
assert(!main.move(now: 5.51))
main.touch(true, now: 5.61)
assert(main.move(now: 5.68))
main.touch(false, now: 5.70)
assert(main.move(now: 6.4))
assert(!main.move(now: 6.6))
print("Main menu: held click, fast distinct clicks, long swipe, combined input and momentum passed")
SWIFT
xcrun swift build/mpgc-global.swift
