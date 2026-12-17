#pragma once
// Shared by the portable presenters, the scene bridge and the SwiftUI renderer.
// Every display call owns its strings. Reject incomplete snapshots before layout.
enum {
  MP_VIEW_INFO,
  MP_VIEW_SYNOPSIS,
  MP_VIEW_EPISODE,
  MP_VIEW_WATCHED,
  MP_VIEW_SOURCE,
  MP_VIEW_TABS,
  MP_VIEW_SHELF,
  MP_VIEW_CAPTION,
  MP_VIEW_FILTER,
  MP_VIEW_ACTION,
  MP_VIEW_CREDIT,
  MP_VIEW_ARTWORK,
  MP_VIEW_SUMMARY,
  MP_VIEW_TITLE,
  MP_VIEW_OPTION_HEADER,
  MP_VIEW_PLAYBACK_OPTION,
  MP_VIEW_PROGRAM,
  MP_VIEW_PROFILE,
  MP_VIEW_ACCOUNT,
  MP_VIEW_RATINGS,
  MP_VIEW_REVIEW,
  MP_VIEW_HEADING,
  MP_VIEW_HELP,
  MP_VIEW_DIAGNOSTIC,
  MP_VIEW_QR,
  MP_VIEW_LINK,
  MP_VIEW_NOTICE,
  MP_VIEW_CLOCK,
  MP_VIEW_AMBIENT,
  MP_VIEW_BACKDROP,
  MP_VIEW_SOURCE_HINT,
};
static inline int mp_valid_view(long kind, long fields) {
  switch (kind) {
  case MP_VIEW_INFO:
    return fields == 3;
  case MP_VIEW_SYNOPSIS:
    return fields == 1;
  case MP_VIEW_EPISODE:
    return fields == 6;
  case MP_VIEW_WATCHED:
    return fields == 6;
  case MP_VIEW_SOURCE:
  case MP_VIEW_SOURCE_HINT:
    return fields == 2;
  case MP_VIEW_TABS:
    return fields % 5 == 0;
  case MP_VIEW_SHELF:
    return fields == 1;
  case MP_VIEW_CAPTION:
    return fields == 2;
  case MP_VIEW_FILTER:
    return fields == 2;
  case MP_VIEW_ACTION:
    return fields == 5;
  case MP_VIEW_CREDIT:
    return fields == 1;
  case MP_VIEW_ARTWORK:
    return fields == 0;
  case MP_VIEW_SUMMARY:
    return fields == 2;
  case MP_VIEW_TITLE:
    return fields == 1;
  case MP_VIEW_OPTION_HEADER:
    return fields == 2;
  case MP_VIEW_PLAYBACK_OPTION:
    return fields == 5;
  case MP_VIEW_PROGRAM:
    return fields == 15;
  case MP_VIEW_PROFILE:
    return fields == 4;
  case MP_VIEW_NOTICE:
  case MP_VIEW_CLOCK:
  case MP_VIEW_ACCOUNT:
    return fields == 3;
  case MP_VIEW_RATINGS:
    return fields == 13;
  case MP_VIEW_REVIEW:
    return fields == 7;
  case MP_VIEW_AMBIENT:
  case MP_VIEW_HEADING:
    return fields == 2;
  case MP_VIEW_HELP:
    return fields >= 3 && fields % 3 == 0;
  case MP_VIEW_BACKDROP:
  case MP_VIEW_QR:
    return fields == 0;
  case MP_VIEW_LINK:
    return fields == 4;
  case MP_VIEW_DIAGNOSTIC:
    return fields == 5;
  default:
    return 0;
  }
}
