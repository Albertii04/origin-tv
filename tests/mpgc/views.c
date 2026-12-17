// Check the snapshot contract without Apple TV hardware or an account.
#include "ViewKinds.h"
#include <assert.h>
#include <stdio.h>

int main(void) {
  assert(mp_valid_view(MP_VIEW_INFO, 3));
  assert(mp_valid_view(MP_VIEW_CLOCK, 3));
  assert(mp_valid_view(MP_VIEW_BACKDROP, 0));
  assert(mp_valid_view(MP_VIEW_NOTICE, 3));
  assert(mp_valid_view(MP_VIEW_AMBIENT, 2));
  assert(mp_valid_view(MP_VIEW_QR, 0));
  assert(!mp_valid_view(MP_VIEW_QR, 1));
  assert(mp_valid_view(MP_VIEW_LINK, 4));
  assert(!mp_valid_view(MP_VIEW_LINK, 3));
  assert(mp_valid_view(MP_VIEW_ARTWORK, 0));
  assert(mp_valid_view(MP_VIEW_PROGRAM, 15));
  assert(mp_valid_view(MP_VIEW_SOURCE, 2));
  assert(mp_valid_view(MP_VIEW_SOURCE_HINT, 2));
  assert(!mp_valid_view(MP_VIEW_SOURCE_HINT, 1));
  assert(mp_valid_view(MP_VIEW_ACTION, 5));
  assert(mp_valid_view(MP_VIEW_EPISODE, 6));
  assert(mp_valid_view(MP_VIEW_WATCHED, 6));
  assert(!mp_valid_view(MP_VIEW_EPISODE, 5));
  assert(!mp_valid_view(MP_VIEW_PROGRAM, 9));
  assert(!mp_valid_view(MP_VIEW_RATINGS, 12));
  assert(!mp_valid_view(-1, 0));
  assert(!mp_valid_view(999, 1));
  for (int i = 0; i < 80; ++i) {
    assert(mp_valid_view(MP_VIEW_TABS, i) == (i % 5 == 0));
    assert(mp_valid_view(MP_VIEW_HELP, i) == (i >= 3 && i % 3 == 0));
  }
  puts("MPGC view contracts OK");
  return 0;
}
