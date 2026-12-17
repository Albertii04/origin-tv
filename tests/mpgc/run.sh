#!/bin/bash
set -eu
cd "$(dirname "$0")/../.."
mkdir -p build
bash tests/mpgc/navigation.sh
xcrun clang -Wall -Werror -Isrc/platform/tvos tests/mpgc/views.c -o build/view-test
build/view-test
xcrun clang -fobjc-arc -fblocks -framework Foundation -lz -Isrc/platform/tvos tests/mpgc/data.m src/platform/tvos/MPGCData.m -o build/guide-test
build/guide-test "$@"
