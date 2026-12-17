#!/bin/bash
set -eu
cd "$(dirname "$0")/../.."
mkdir -p build
xcrun clang -fobjc-arc -fblocks -framework Foundation -lz -Isrc/platform/tvos tests/mpgc/data.m src/platform/tvos/MPGCData.m -o build/guide-test
build/guide-test "$@"
