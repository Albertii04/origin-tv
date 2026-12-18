#pragma once
// Read ahead opportunistically. Never require five minutes to start playback.
#define MP_BUFFER_SECONDS 300
#define MP_BUFFER_DEFAULT "300"
#define MP_REFILL_SECONDS 4
#define MP_REFILL_DEFAULT "4"
#if SB_REMOTE_PAD
#define MP_BUFFER_SETTING MP_BUFFER_DEFAULT
#else
#define MP_BUFFER_SETTING "0"
#endif
