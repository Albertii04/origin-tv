#!/bin/bash
set -eu
cd "$(dirname "$0")/../.."
mkdir -p build
bash tests/mpgc/navigation.sh
xcrun swiftc src/platform/tvos/Source*.swift tests/mpgc/sources.swift -o build/mpgc-sources
build/mpgc-sources
# SDL2 is also available in the dependency build's include directory via CPATH.
xcrun clang -std=c11 -D_GNU_SOURCE -DSB_REMOTE_PAD=1 -ffunction-sections -fdata-sections -pthread \
  -Isrc -Ithird_party/cjson -I/opt/homebrew/include -I/usr/local/include tests/mpgc/probes.c \
  third_party/cjson/cJSON.c -Wl,-dead_strip -lm -o build/mpgc-probes
build/mpgc-probes
xcrun clang -std=c11 -D_GNU_SOURCE -DSB_REMOTE_PAD=1 -DSB_BEST_PURE -Wall -Wextra -Wno-missing-field-initializers -Wno-unused-parameter -O1 -Isrc -Ithird_party/cjson tests/mpgc/autoplay.c src/core/best.c third_party/cjson/cJSON.c -lm -o build/mpgc-autoplay
build/mpgc-autoplay
xcrun clang -Wall -Werror -Isrc/platform/tvos tests/mpgc/views.c -o build/view-test
build/view-test
xcrun clang -fobjc-arc -fblocks -framework Foundation -lz -Isrc/platform/tvos tests/mpgc/data.m src/platform/tvos/MPGCData.m -o build/guide-test
build/guide-test "$@"
xcrun clang -DSB_REMOTE_PAD=1 -Isrc -Ithird_party/cjson -Wl,-dead_strip tests/mpgc/selector.c src/platform/iphone/Selector.c src/core/subs_lang.c -o build/mpgc-selector
build/mpgc-selector
